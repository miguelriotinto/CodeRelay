import SwiftUI
import SwiftTerm
import AppKit
import os.log
import CodeRelayClient
import CodeRelayKit

/// Diagnostic logger for the idle-no-echo bug. Filter Console.app on
/// subsystem com.coderelay.client and category EchoDiag.
private let echoDiag = Logger(subsystem: "com.coderelay.client",
                              category: "EchoDiag")

/// Wraps a SwiftTerm TerminalView and intercepts Cmd+V to handle image paste.
final class PasteAwareTerminalView: TerminalView {

    /// Callback when an image was found on the pasteboard and handled.
    var onImagePaste: ((Data) -> Void)?

    override init(frame: CGRect) {
        super.init(frame: frame)
        registerForDraggedTypes([.png, .tiff, .fileURL])
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        registerForDraggedTypes([.png, .tiff, .fileURL])
    }

    override func paste(_ sender: Any) {
        // If the clipboard holds an image, handle it specially.
        if let pngData = ImagePasteHandler.extractFromPasteboard() {
            onImagePaste?(pngData)
            return
        }
        // Otherwise, fall through to SwiftTerm's default text paste.
        super.paste(sender)
    }

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        if sender.draggingPasteboard.availableType(from: [.png, .tiff, .fileURL]) != nil {
            return .copy
        }
        return []
    }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        let pasteboard = sender.draggingPasteboard

        // Direct image data first.
        if let pngData = ImagePasteHandler.extractFromPasteboard(pasteboard) {
            onImagePaste?(pngData)
            return true
        }

        // File URLs: look for image extensions.
        if let urls = pasteboard.readObjects(forClasses: [NSURL.self], options: nil) as? [URL] {
            for url in urls {
                if let pngData = ImagePasteHandler.convertFileToPNG(at: url) {
                    onImagePaste?(pngData)
                    return true
                }
            }
        }
        return false
    }
}

extension PasteAwareTerminalView {
    /// The emulator's width, and the text of one visible row. The test bundle
    /// cannot link SwiftTerm itself (it is linked statically into the app), so
    /// tests read the screen through these.
    var gridColumns: Int { getTerminal().cols }

    func visibleLine(_ row: Int) -> String {
        getTerminal().getLine(row: row)?.translateToString(trimRight: true) ?? ""
    }
}

/// Holds a PasteAwareTerminalView alongside its SwiftTerm delegate (coordinator)
/// so the delegate's strong reference outlives any single SwiftUI render.
final class CachedTerminal {
    let view: PasteAwareTerminalView
    let delegate: TerminalCoordinator

    init(view: PasteAwareTerminalView, delegate: TerminalCoordinator) {
        self.view = view
        self.delegate = delegate
    }
}

/// A SwiftUI-hosted container that reuses cached terminal views across session
/// switches. The active session's terminal is shown; others are hidden subviews
/// preserving their SwiftTerm scrollback for instant swap-back.
struct TerminalContainerView: NSViewRepresentable {
    @ObservedObject var coordinator: SessionCoordinator
    var fontSize: CGFloat

    /// Tracks the last session id that received keyboard focus so we only
    /// fire `makeFirstResponder` on actual session switches. `updateNSView`
    /// is called on many SwiftUI triggers (size change, coordinator publish,
    /// tab switch); refocusing on each one wastes work and can steal focus
    /// from modals.
    final class Coordinator {
        var lastFocusedId: UUID?
    }

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeNSView(context: Context) -> NSView {
        let host = TerminalHostView(frame: .zero)
        host.wantsLayer = true
        host.layer?.backgroundColor = NSColor.black.cgColor
        return host
    }

    func updateNSView(_ host: NSView, context: Context) {
        guard let activeId = coordinator.activeSessionId,
              let viewModel = coordinator.viewModel(for: activeId) else {
            // No active session — hide everything.
            for subview in host.subviews { subview.isHidden = true }
            return
        }

        let cached = cachedOrMake(for: activeId, viewModel: viewModel, host: host)

        // Add to view hierarchy once; subsequent swaps just toggle visibility.
        // The host (TerminalHostView) frames it in `layout()`: whole columns,
        // centred, equal margins left and right.
        if cached.view.superview !== host {
            cached.view.translatesAutoresizingMaskIntoConstraints = true
            host.addSubview(cached.view)
            host.needsLayout = true
        }

        // Toggle visibility instead of removing to preserve SwiftTerm's scrollback and parse state
        for subview in host.subviews {
            subview.isHidden = (subview !== cached.view)
        }

        let newFont = NSFont.monospacedSystemFont(ofSize: fontSize, weight: .regular)
        if cached.view.font != newFont {
            cached.view.font = newFont
            host.needsLayout = true   // the cell width, and so the centring, changed
        }

        cached.delegate.viewModel = viewModel
        echoDiag.info("updateNSView wiring session=\(activeId.uuidString.prefix(8), privacy: .public)")
        viewModel.onTerminalOutput = { [weak view = cached.view] data in
            guard let view else { return }
            view.feed(byteArray: Array(data)[...])
        }
        viewModel.onReplayFlushed = { [weak view = cached.view] in
            DispatchQueue.main.async {
                guard let view else { return }
                let currentScrollback = view.getTerminal().options.scrollback
                view.changeScrollback(currentScrollback)
                view.getTerminal().updateFullScreen()
                view.needsDisplay = true
            }
        }
        // Order matters: terminalReady() flushes the pending buffer through the
        // newly-wired callback — and only once the terminal has its real grid
        // (see `TerminalHostView.runWhenSized`).
        if let sizedHost = host as? TerminalHostView {
            sizedHost.runWhenSized { [weak viewModel] in viewModel?.terminalReady() }
        } else {
            viewModel.terminalReady()
        }

        if context.coordinator.lastFocusedId != activeId {
            context.coordinator.lastFocusedId = activeId
            DispatchQueue.main.async { [weak view = cached.view] in
                view?.window?.makeFirstResponder(view)
            }
        }
    }

    // MARK: - Cache Lookup

    private func cachedOrMake(
        for sessionId: UUID,
        viewModel: TerminalViewModel,
        host: NSView
    ) -> CachedTerminal {
        if let existing = coordinator.cachedTerminalView(for: sessionId) as? CachedTerminal {
            return existing
        }
        let delegate = TerminalCoordinator(viewModel: viewModel)
        let terminal = PasteAwareTerminalView(frame: host.bounds)
        terminal.terminalDelegate = delegate
        // Go through the delegate, never a captured view model: a cached terminal
        // outlives its session's view model (switching away via new/attach drops it,
        // switching back makes a fresh one), and `updateNSView` re-points only
        // `delegate.viewModel`. A captured weak view model went nil there, so
        // image paste silently did nothing while typing still worked.
        terminal.onImagePaste = { [weak delegate] data in
            delegate?.viewModel?.sendPasteImage(data)
        }
        terminal.nativeBackgroundColor = .black
        terminal.nativeForegroundColor = .white
        terminal.font = NSFont.monospacedSystemFont(ofSize: fontSize, weight: .regular)
        terminal.installColors(TerminalPalette.colors)

        let cached = CachedTerminal(view: terminal, delegate: delegate)
        coordinator.registerLiveTerminal(for: sessionId, view: cached)
        return cached
    }
}

// MARK: - SwiftTerm Delegate

/// Handles callbacks from SwiftTerm. Kept outside the representable so its
/// lifetime matches the cached terminal view, not the SwiftUI render cycle.
final class TerminalCoordinator: NSObject, TerminalViewDelegate {
    weak var viewModel: TerminalViewModel?

    init(viewModel: TerminalViewModel) {
        self.viewModel = viewModel
    }

    /// SwiftTerm calls this on the main thread, once per key, in key order.
    /// Hand the bytes over synchronously: a `Task` hop per key carries no
    /// ordering guarantee and shuffled fast input.
    func send(source: TerminalView, data: ArraySlice<UInt8>) {
        let bytes = Data(data)
        MainActor.assumeIsolated {
            viewModel?.sendInput(bytes)
        }
    }

    func sizeChanged(source: TerminalView, newCols: Int, newRows: Int) {
        guard newCols > 0, newRows > 0 else { return }
        let cols = UInt16(newCols)
        let rows = UInt16(newRows)
        Task { @MainActor [weak self] in
            self?.viewModel?.sendResize(cols: cols, rows: rows)
            self?.viewModel?.terminalReady()
        }
    }

    func setTerminalTitle(source: TerminalView, title: String) {
        Task { @MainActor [weak self] in
            self?.viewModel?.terminalTitle = title
            self?.viewModel?.onTitleChanged?(title)
        }
    }

    func hostCurrentDirectoryUpdate(source: TerminalView, directory: String?) {}
    func scrolled(source: TerminalView, position: Double) {}

    func clipboardCopy(source: TerminalView, content: Data) {
        if let str = String(data: content, encoding: .utf8) {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(str, forType: .string)
        }
    }

    func rangeChanged(source: TerminalView, startY: Int, endY: Int) {}

    /// ⌘-click on a link. SwiftTerm's default opens *any* target with
    /// `NSWorkspace`, including `file:` and our own `coderelay:` links, so every
    /// link goes through `TerminalLinkPolicy`: web and mail links open, a link
    /// whose text hides its target asks first, the rest do nothing.
    func requestOpenLink(source: TerminalView, link: String, params: [String: String]) {
        let hit = TerminalLinkResolver.hit(forTarget: link, in: source.getTerminal())
        switch hit.decision {
        case .open(let url):
            NSWorkspace.shared.open(url)
        case .confirm(let url):
            confirmOpen(url, over: source.window)
        case .reject:
            NSSound.beep()
        }
    }

    private func confirmOpen(_ url: URL, over window: NSWindow?) {
        let alert = NSAlert()
        alert.messageText = "Open Link?"
        alert.informativeText = url.absoluteString
        alert.addButton(withTitle: "Open")
        alert.addButton(withTitle: "Copy Link")
        alert.addButton(withTitle: "Cancel")
        let handle: (NSApplication.ModalResponse) -> Void = { response in
            switch response {
            case .alertFirstButtonReturn:
                NSWorkspace.shared.open(url)
            case .alertSecondButtonReturn:
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(url.absoluteString, forType: .string)
            default:
                break
            }
        }
        if let window {
            alert.beginSheetModal(for: window, completionHandler: handle)
        } else {
            handle(alert.runModal())
        }
    }
}

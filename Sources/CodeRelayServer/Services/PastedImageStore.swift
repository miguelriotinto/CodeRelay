import Foundation
import CodeRelayKit

/// Where a device's pasted image goes when the host has no clipboard to hold
/// it: a file under `~/.coderelay/pastes/`, whose path is then pasted into the
/// session.
///
/// A headless Linux host (an SSH-only box, a server with no compositor) has no
/// selection to write and no `wl-copy`/`xclip` to write it with, so
/// `LinuxClipboardService` fails there by construction. Coding agents attach an
/// image when the path of an image file is pasted, the same way they do for a
/// file dragged onto the terminal (probed against Claude Code 2.1 on Ubuntu:
/// a bracketed paste of the path becomes `[Image #1]`), so the path is a
/// delivery that needs no display server at all.
public struct PastedImageStore: Sendable {
    /// Pastes older than this are deleted on the next save.
    public static let maxAge: TimeInterval = 24 * 60 * 60
    /// At most this many files are kept, newest first.
    public static let maxFiles = 50

    public let directory: URL

    public init(directory: URL = RelayConfig.configDirectory.appendingPathComponent("pastes")) {
        self.directory = directory
    }

    /// Writes `imageData` as a new `0600` PNG and returns its path, or nil when
    /// the directory or the file cannot be written.
    public func save(_ imageData: Data, now: Date = Date()) -> String? {
        let fm = FileManager.default
        do {
            try fm.createDirectory(at: directory, withIntermediateDirectories: true,
                                   attributes: [.posixPermissions: 0o700])
            reap(now: now)
            let file = directory.appendingPathComponent("paste-\(UUID().uuidString).png")
            guard fm.createFile(atPath: file.path, contents: imageData,
                                attributes: [.posixPermissions: 0o600]) else { return nil }
            return file.path
        } catch {
            return nil
        }
    }

    /// Deletes pastes past `maxAge`, then the oldest beyond `maxFiles - 1` so
    /// the save that follows stays within the cap.
    func reap(now: Date) {
        let fm = FileManager.default
        guard let entries = try? fm.contentsOfDirectory(
            at: directory, includingPropertiesForKeys: [.contentModificationDateKey]) else { return }
        let pastes = entries
            .filter { $0.lastPathComponent.hasPrefix("paste-") && $0.pathExtension == "png" }
            .map { url -> (URL, Date) in
                let modified = (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?
                    .contentModificationDate ?? .distantPast
                return (url, modified)
            }
            .sorted { $0.1 > $1.1 }
        for (index, paste) in pastes.enumerated()
        where index >= Self.maxFiles - 1 || now.timeIntervalSince(paste.1) > Self.maxAge {
            try? fm.removeItem(at: paste.0)
        }
    }
}

/// How one pasted image reached the session.
public enum ImagePasteDelivery: Equatable, Sendable {
    /// On the host clipboard; the session is told a paste happened.
    case clipboard
    /// In a file; its path is pasted into the session.
    case file(path: String)
    case failed
}

/// The host clipboard first, a file when the host has none.
public struct ImagePasteRouter: Sendable {
    let clipboard: any ClipboardService
    let store: PastedImageStore

    public init(clipboard: any ClipboardService, store: PastedImageStore = PastedImageStore()) {
        self.clipboard = clipboard
        self.store = store
    }

    public func deliver(_ imageData: Data) -> ImagePasteDelivery {
        if clipboard.pasteImage(imageData) { return .clipboard }
        if let path = store.save(imageData) { return .file(path: path) }
        return .failed
    }
}

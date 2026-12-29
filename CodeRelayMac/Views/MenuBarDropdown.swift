import SwiftUI
import AppKit
import CodeRelayClient
import CodeRelayKit

struct MenuBarDropdown: View {
    @StateObject private var viewModel = MenuBarViewModel()
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            // Header: connection
            HStack(spacing: 6) {
                Circle()
                    .fill(viewModel.connectionColor)
                    .frame(width: 8, height: 8)
                Text(viewModel.connectionLabel)
                    .font(.headline)
            }
            .padding(.horizontal, 12)
            .padding(.top, 10)
            .padding(.bottom, 6)

            menuSeparator

            // Session list
            if viewModel.groups.allSatisfy({ $0.sessions.isEmpty }) {
                Text("No active sessions")
                    .foregroundStyle(.secondary)
                    .font(.caption)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
            } else {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(viewModel.groups) { group in
                        if let title = group.title {
                            HStack(spacing: 6) {
                                Circle().fill(group.statusColor).frame(width: 6, height: 6)
                                Text(title).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                            }
                            .padding(.horizontal, 12).padding(.top, 6).padding(.bottom, 2)
                        }
                        ForEach(group.sessions, id: \.id) { session in
                            SessionMenuRow(
                                session: session,
                                activity: viewModel.activityStates[session.id] ?? .active,
                                agentId: viewModel.agentIds[session.id],
                                isActive: session.id == viewModel.activeSessionId,
                                onSelect: { activate(SessionRef(serverId: group.id, sessionId: session.id)) }
                            )
                        }
                    }
                }
            }

            menuSeparator

            // Actions
            VStack(alignment: .leading, spacing: 0) {
                MenuButton(label: "Open Window") {
                    MainWindowPresenter.show(openWindow)
                }
                newSessionItem
                MenuButton(label: "Attach Session...") {
                    if let coordinator = ActiveCoordinatorRegistry.shared.coordinator {
                        coordinator.showQRScanner = true
                    }
                    MainWindowPresenter.show(openWindow)
                }
                .disabled(ActiveCoordinatorRegistry.shared.coordinator == nil)
                MenuButton(label: "Servers...") {
                    NotificationCenter.default.post(name: .showServerList, object: nil)
                    MainWindowPresenter.show(openWindow)
                }
                MenuButton(label: "Settings...") {
                    NSApp.sendAction(Selector(("showSettingsWindow:")), to: nil, from: nil)
                }

                menuSeparator

                MenuButton(label: "Quit Code[Relay]") {
                    NSApp.terminate(nil)
                }
            }
            .padding(.vertical, 4)
        }
        .frame(width: 280)
    }

    /// Separator inset from both edges so it doesn't touch the popover window border.
    private var menuSeparator: some View {
        Divider()
            .padding(.horizontal, 10)
    }

    private func activate(_ ref: SessionRef) {
        if let hub = ActiveCoordinatorRegistry.shared.hub {
            Task { await hub.select(ref) }
        }
        MainWindowPresenter.show(openWindow)
    }

    /// One connected server: a plain item. Several: a submenu naming each, so
    /// the user picks where the session goes instead of getting the first.
    @ViewBuilder private var newSessionItem: some View {
        let targets = viewModel.newSessionTargets
        if targets.count > 1 {
            Menu {
                ForEach(targets) { target in
                    Button(target.title) { createSession(on: target.id) }
                }
            } label: {
                MenuRowLabel(label: "New Session", showsChevron: true)
            }
            .menuStyle(.button)
            .buttonStyle(.plain)
            .menuIndicator(.hidden)
        } else {
            MenuButton(label: "New Session") {
                if let target = targets.first { createSession(on: target.id) }
            }
            .disabled(targets.isEmpty)
        }
    }

    private func createSession(on serverId: UUID) {
        if let hub = ActiveCoordinatorRegistry.shared.hub {
            Task { await hub.createSession(on: serverId) }
        }
        MainWindowPresenter.show(openWindow)
    }
}

/// Brings the main window forward, whatever state it is in. A closed SwiftUI
/// window is gone from `NSApp.windows`, so "find a window and order it front"
/// finds nothing — the scene has to be asked for a new one.
@MainActor
enum MainWindowPresenter {
    static let sceneId = "main"

    static func show(_ openWindow: OpenWindowAction) {
        NSApp.activate(ignoringOtherApps: true)
        if let window = NSApp.windows.first(where: isMainWindow) {
            if window.isMiniaturized { window.deminiaturize(nil) }
            window.makeKeyAndOrderFront(nil)
        } else {
            openWindow(id: sceneId)
        }
    }

    /// SwiftUI names a scene's windows `<scene id>-AppWindow-<n>`; Settings
    /// and the menu bar panel must not match.
    static func isMainWindow(_ window: NSWindow) -> Bool {
        window.identifier?.rawValue.hasPrefix(sceneId + "-") == true
    }
}

private struct SessionMenuRow: View {
    let session: SessionInfo
    let activity: ActivityState
    let agentId: String?
    let isActive: Bool
    let onSelect: () -> Void

    @State private var isHovering = false

    var body: some View {
        Button(action: onSelect) {
            HStack(spacing: 8) {
                Image(systemName: icon)
                    .foregroundStyle(iconColor)
                    .font(.system(size: 10))
                Text(session.name ?? String(session.id.uuidString.prefix(8)))
                    .foregroundStyle(.primary)
                Spacer()
                if isActive {
                    Image(systemName: "checkmark")
                        .foregroundStyle(.blue)
                        .font(.caption)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
            .background(
                RoundedRectangle(cornerRadius: 4)
                    .fill(isHovering ? Color.accentColor.opacity(0.25) : Color.clear)
                    .padding(.horizontal, 6)
            )
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            isHovering = hovering
        }
    }

    private var icon: String {
        switch activity {
        case .agentActive: return "circle.fill"
        case .agentIdle:   return "circle.lefthalf.filled"
        case .idle, .active: return "circle"
        }
    }
    private var iconColor: Color {
        switch activity {
        case .agentActive, .agentIdle:
            return AgentColorPalette.color(for: agentId)
        case .idle, .active: return .secondary
        }
    }
}

private struct MenuButton: View {
    let label: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            MenuRowLabel(label: label)
        }
        .buttonStyle(.plain)
    }
}

/// The row every action in the dropdown shares, so a submenu row lines up
/// with the plain ones.
private struct MenuRowLabel: View {
    let label: String
    var showsChevron = false

    @State private var isHovering = false
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        HStack {
            Text(label)
            Spacer()
            if showsChevron {
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
        }
        .foregroundStyle(isEnabled ? .primary : .tertiary)
        .padding(.horizontal, 12)
        .padding(.vertical, 5)
        .contentShape(Rectangle())
        .background(
            RoundedRectangle(cornerRadius: 4)
                .fill(isHovering && isEnabled ? Color.accentColor.opacity(0.25) : Color.clear)
                .padding(.horizontal, 6)
        )
        .onHover { hovering in
            isHovering = hovering
        }
    }
}

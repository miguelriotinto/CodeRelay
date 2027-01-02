# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Build & Test Commands

```bash
swift build                                    # Build all SPM targets
swift test                                     # Run all tests
swift test --filter CodeRelayKitTests        # One test suite
swift test --filter testTokenGeneration        # One test by name
```

**Server management** (always use CLI, never run server binary directly or pkill):
```bash
swift run coderelay load --ws-port 9200     # Install + start launchd service
swift run coderelay unload                  # Remove launchd service
swift run coderelay start|stop|restart      # Manage running service
swift run coderelay status                  # Check service status
swift run coderelay health                  # Health check
swift run coderelay logs show               # View logs
swift run coderelay token create --port 9100 --label "dev"  # Create auth token
```

Note: Service commands are top-level (`coderelay stop`), while token/session/config/log commands are grouped (`coderelay token create`, `coderelay session list`, etc.).

Every server-side name is `coderelay`: the binaries `coderelay` / `coderelay-server`, the config dir `~/.coderelay`, the launchd label `com.coderelay.server`, the systemd unit `coderelay.service`, the session env vars `CODERELAY_SESSION_ID` / `CODERELAY_ADMIN_PORT`, the hook script `coderelay-state-hook.sh`, Homebrew's `var/log/coderelay` and the Linux server tarball `coderelay-server-vX.Y.Z-linux-x86_64.tar.gz`. The rename from the previous product name was a hard cut after v0.3.54 — no aliases, no config-dir migration, no legacy deep-link scheme; `CHANGELOG.md` carries the one-time migration commands. The only names left from before are the apps' on-device persistence keys (UserDefaults / Keychain / DataStore), kept because renaming them would erase every device's saved servers and tokens. On Arch the desktop client's launcher is `/usr/bin/coderelay-app`, because `/usr/bin/coderelay` is the CLI.

**iOS app**: Open `CodeRelay.xcodeproj` in Xcode, Cmd+R. After changing CodeRelayClient or CodeRelayKit sources, rebuild the iOS app in Xcode to pick up changes.

**Ship iOS with Xcode 27.1 or later (iOS 27.1 SDK).** iPhone Duo gates its
layout on the SDK an app links against, with no Info.plist key or build
setting: built with the iOS 26 SDK the app runs centred on the open inner
display with empty space around it and left of the status bar on the closed
outer display; built with the iOS 27.1 SDK it fills both displays and the
system lays container toolbars out vertically beside the right-edge status
bar. CI's iOS and macOS app builds and the TestFlight archive
(`apple-release.yml`) all run on the `xcode-27` runner label (preview), so what
CI compiles is what ships; so does the `swift build + test` job, on the
toolchain that builds the macOS server bottle. Xcode 27
no longer bundles the Metal toolchain SwiftTerm's shader needs:
`xcodebuild -downloadComponent MetalToolchain` once per machine, and
`xcodebuild -downloadPlatform iOS` for the iOS 27.1 simulator runtime
(`iPhone Duo` device type; posture controls live in Device Hub, not `simctl`).
On Duo the status bar column is a horizontal safe-area inset on both displays
(and can sit on either side). `ActiveTerminalView` lets the terminal and key
bar bleed under it on purpose — Netflix-style, ~8 more columns for a few
unreadable cells under the frosted status pill and, when closed, the camera —
while its custom top bar stays inside the safe area so no control can land
under the camera. `StatusColumnInset.swift` holds the only other exceptions,
gated on a regular vertical size class (in iPhone landscape the inset is the
notch / Dynamic Island and is always honoured): centred messages and empty
states (`centredOnDisplay`), the loading sheet and notice pill
(`spansStatusColumn`), and the sessions sheet's list at its half-height detent
only (`listSpansStatusColumn`, explicit 20 pt margins); that sheet has no
navigation bar — its "Sessions"/Done title is an unpadded list row
(`SessionsSheetHeader`), because the system bar stays in the safe area and
left Done short of the rows. The splash ignores all
safe areas. Sheets with toolbar items keep the inset: at full height the iOS
27.1 SDK lays their toolbar out vertically IN the status column, and spanning
rows slide under those buttons. Every other view honours the inset.

**Launchd**: Plist at `~/Library/LaunchAgents/com.coderelay.server.plist`. The `load` command locates the server binary via a fallback chain: sibling of the CLI binary, `/opt/homebrew/bin/`, `/usr/local/bin/`, `~/.coderelay/bin/`.

**Linux server**: the same `CodeRelayServer`/`CodeRelayCLI`/`CodeRelayKit` targets build and run on Linux (Arch/Omarchy and any systemd host) — see `docs/linux-server-spec.md`. `Package.swift` is platform-conditional: under `os(Linux)` the Apple client library (`CodeRelayClient`) is not declared. `swift build && swift test` run there. The service is a **systemd user unit** (`coderelay.service`), not launchd; `coderelay load/unload/start/stop/restart` drive `systemctl --user` via the `ServicePlatform` seam (`LaunchdService` on macOS, `SystemdService` on Linux). CI fails if the Linux resolve changes `Package.resolved`. The `linux-server` CI job builds and tests on Ubuntu.

## Release Process

**Nothing that ships is built locally** — `docs/RELEASING.md` has the full map, the secrets and the break-glass manual upload. Use `/coderelay-deploy [ios|android|mac|server|all]` to start the GitHub Actions runs and verify them; `/coderelay-health` for a read-only "is everything published and running?" check. Those skills own the publish targets and the mandatory verification steps — never claim something is published without running them.

- **Apple apps:** `apple-release.yml` (`workflow_dispatch`, `platform: ios|macos|both`) archives on `xcode-27` and uploads to TestFlight, gated on a green `CI` run covering the commit. After a Mac upload, `macos-dmg` publishes the same build as a Developer ID-signed, notarized `CodeRelay-<version>.dmg` to the public repo `miguelriotinto/coderelay-app` (`Scripts/ci/mac-dmg.sh`; certificate + profile expire 2027-02-01 — `docs/RELEASING.md`). The build number is App Store Connect's highest + 1 — never bump `CURRENT_PROJECT_VERSION` in `project.yml` for a release (it is only a floor) — and each upload is tagged `ios-build-<N>` / `mac-build-<N>`.
- **Mac server:** a CI-built arm64 Homebrew bottle, attached to the `vX.Y.Z` release; the `homebrew` job writes the bottle into the tap and into `Formula/coderelay.rb` on `main` — do not hand-edit its url/sha256/bottle.

- **The user installs APKs by downloading from GitHub Releases on the phone — the Android device is NOT adb-connected to this machine.** Never assume `adb install` reaches the user's device.
- **A `vX.Y.Z` tag is the release.** `release.yml` builds and publishes the Linux client tarball, the Linux server + CLI tarball and the Android APK together, with a release body sectioned per platform, then builds the macOS server bottle and bumps the Homebrew tap, and attaches Arch packages of the Linux client and server (`arch-packages`: built from the checked-in PKGBUILDs, install-tested in a clean Arch container) for `sudo pacman -U <url>` — there is no AUR package. The APK is only signed with the project key when the `ANDROID_KEYSTORE_*` repo secrets exist (see `CodeRelayAndroid/RELEASE.md`); until then it is debug-signed and the body flags it.

## Architecture

Five SPM targets + iOS app + macOS app (both XcodeGen-managed via `project.yml`):

- **CPTYShim** — C shim for `forkpty` used by PTYSession.
- **CodeRelayKit** — Shared library: wire-protocol models, config, and the pluggable `CodingAgent` registry. Used by all other targets.
- **CodeRelayServer** — NIO-based server: `WebSocketServer` (port 9200, optional TLS via NIO-SSL) + `AdminHTTPServer` (port 9100, localhost-only). Actor-based (`SessionManager`, `TokenStore`, `PTYSession`). `RelayMessageHandler` holds a **shared static `JSONEncoder`/`JSONDecoder` — a single pair across all connections**.
- **CodeRelayCLI** — ArgumentParser CLI (`coderelay`): token/session/config/service/log management. Talks to the admin HTTP API; `AdminClient` requests timeout at 10 s (127.0.0.1-only).
- **CodeRelayClient** — URLSessionWebSocketTask client: transport, session lifecycle, cross-platform coordination, auth. Also hosts the shared UI atoms under `Views/` used by both apps.
- **CodeRelayApp/** — iOS SwiftUI app (not in SPM, uses Xcode project). Depends on CodeRelayClient + SwiftTerm.
- **CodeRelayMac/** — macOS SwiftUI app (not in SPM, uses Xcode project). Menu-bar persistent, single-window with sidebar + native tab support, full iOS feature parity.

### Wire Protocol

All WebSocket messages use `MessageEnvelope`: `{"type":"<type_string>","payload":{...}}`. The envelope decoder checks `ClientMessage.allTypeStrings` first, then `ServerMessage.allTypeStrings`. **Type strings must be unique across both sets** — the server's session list response uses `"session_list_result"` (not `"session_list"`) to avoid collision with the client's `"session_list"` request.

`ClientMessage` and `ServerMessage` cannot be decoded standalone — they must go through `MessageEnvelope`. Terminal I/O (`input`/`output`) uses raw binary WebSocket frames, not the envelope protocol.

**Protocol versioning**: Client sends `protocolVersion` in `auth_request`; server responds with `protocolVersion` in `auth_success`. `minProtocolVersion` is 0 for backward compatibility with older clients. **v3** (multi-server spec, `docs/superpowers/specs/2026-10-28-multi-server-sessions-design.md`) added optional `serverId`/`serverName` to `auth_success` and `pair_success` (`ServerIdentity` in CodeRelayKit; omitted when nil, so v2 peers interoperate), put `serverId` into push payloads and `?server=<id>` onto push deep links, and namespaced the push collapse key by instance id. The id lives in `~/.coderelay/instance.json` (`ServerIdentityStore`), minted once and never regenerated unless the file is corrupt. **v4** (session takeover notices, `docs/superpowers/specs/2026-10-31-session-takeover-notices-design.md`) added the server push `session_ended {sessionId, reason: exited|terminated|expired}`, sent to the owning token's connections that authenticated with v4 or later (older clients would log a decode warning per event); a client-initiated terminate gets both `session_terminated` and `session_ended`, so client handling is idempotent. Clients only expect ended notices from v4 relays.

**Ownership is per token, so a shared token is a shared pane.** `session_list` returns every session the token owns; two devices on one token each see the other's sessions as their own — that is configuration, not a client bug. `auth_request` carries an optional `deviceId` (the same id push registration sends; all four clients, omitted when nil, no version bump). `TokenStore.recordDevice` keeps a bounded `devices` map on `TokenInfo` (`TokenDeviceSharing`: 7-day window, 16 ids, cleared by rotate) and the relay logs one error line when a second device joins a token — once per device joining, not per reconnect. `coderelay token list` shows a DEVICES column (`2 (shared)`). The fix is one token per device. `session_create`'s `scrollbackBytes` is the same additive-optional-field pattern as `deviceId` and `auth_success.capabilities`: a trailing `Int?` on `ClientMessage.sessionCreate` and `ServerMessage.sessionCreated`, omitted when nil, needing no version bump — the server clamps it into `RelayConfig.scrollbackOverrideRange` rather than rejecting it (see "Memory Bounds").

**Scrollback replay**: After `session_attached` / `session_resumed`, the server sends ring-buffer scrollback as binary frames, then a `replay_complete` envelope, then `session_activity`, before live PTY output begins. Always emitted, even when the buffer is empty — clients use it as the "you can render now" signal. The client (`TerminalViewModel`) holds incoming bytes in `pendingOutput` while `isReplaying` is true (set by the coordinator before attach/resume) and flushes them in one batch on `endReplay()`. This keeps SwiftTerm's `queuePendingDisplay` coalescing 60 fps frames into a single render, so the user sees the final terminal state instead of watching history scroll past. `session_attach`/`session_resume` may carry `cols`/`rows`; the server resizes the PTY to them **before** reading the ring buffer and before the post-replay repaint. A `resize` received while unattached is deferred (`RelayMessageHandler.pendingGrid`) and applied at the next attach/resume/create rather than dropped — the session-switch race where the incoming view's resize landed between `detach` and `resume`. The request's own grid wins over a deferred one (`takeGrid`, which consumes it either way); for `session_create` the grid is the PTY's **spawn** size (`grid?.cols ?? 80`), reported back in `session_created` and stored in `SessionInfo`. A grid arriving after `takeGrid` ran — during the in-flight attach — is applied in `onSuccess` via `applyLatePendingGrid` and is deliberately unordered against the repaint: either interleaving ends with a redraw at the new grid.

### Clipboard Bridging (F11)

Two-way clipboard: device→host was already covered by `paste_image` (base64 PNG → `MacClipboardService`). Host→device is F11: `PTYSession.handleOutput` runs `OSC52Parser` (a pure, tested value type) over the raw PTY stream, decoding OSC 52 clipboard-write sequences (`ESC ] 52 ; <sel> ; <base64> BEL`, or `ESC \` terminator; `?` read-requests are ignored so the device clipboard never leaks into the session; 1 MB decoded cap). A match fires `clipboardHandler`, which `RelayMessageHandler` forwards as a new `clipboard_update` `ServerMessage`. The client (`RelayConnection.onClipboardUpdate` → `SharedSessionCoordinator`) writes it to the device clipboard via the cross-platform `DeviceClipboard` seam (`UIPasteboard`/`NSPasteboard`), **only for the active session** so a background session's copy can't hijack the pasteboard. Any PTY tool that already speaks OSC 52 (tmux, vim, kitty) gets clipboard-to-device sync with no per-tool integration. The other F11 half is Device Pairing, below.

### Clickable Terminal Links

Spec: `docs/superpowers/specs/2026-11-18-clickable-terminal-links-design.md`.
Every client sends a link the user activates in terminal output through ONE rule,
`TerminalLinkPolicy` (Swift `CodeRelayKit`, Kotlin `relay.protocol`; both run
`core-protocol/src/test/resources/terminal-link-vectors.json`): only
`http`/`https`/`mailto` open; `coderelay:` (our own pair/session deep links),
`file:`, `javascript:`, app schemes never do; an OSC 8 link whose visible text is
not its target, or a URL with userinfo, asks first (Open / Copy / Cancel). The RFC
3986 character set is checked explicitly — Foundation and `java.net.URI` disagree
on `|`/`{`, and the two policies must not. Claude Code already wraps URLs in OSC 8
in the relay's plain `xterm-256color` PTY (probed), so no server change exists.

- **iOS — tap.** SwiftTerm finds links but its tap opens only a hover-highlighted
  one (`linkHighlightMode = .hover`; `.always` takes OSC 8 only), which a finger
  never is. `RelayTerminalView` adds a tap + long-press pair that claim a touch only
  when an openable link is under it; SwiftTerm's own single tap / long press
  `require(toFail:)` them. The confirm alert goes through `TerminalLinkPrompt` into
  `WorkspaceAlerts` (the overlay window), never a presenter that may be mid-sheet.
- **macOS — ⌘-click** (SwiftTerm's). Its default `requestOpenLink` handed ANY
  scheme to `NSWorkspace`; `TerminalCoordinator` now routes through the policy.
- **Android — tap.** termlib's `autoDetectUrls` + `onHyperlinkClick` in a shell;
  while a program tracks the mouse the wheel overlay owns the touch, so its tap
  looks the link up first. termlib's snapshot is Kotlin-`internal` (read by
  reflection, like `damage`), and it **drops its soft-wrap flag on every resize**
  (the keyboard!) — `continuesPreviousRow` also joins a full row with a following
  non-blank one.
- **Linux — Ctrl+click** (a bare click belongs to the program or to selection).
  Implicit links only: OSC 8 reaches the emulator as a callback at a cursor
  position that scrolling invalidates. `xdg-open` as argv, off the UI thread.
- **Judging a link by target alone fails closed.** macOS `requestOpenLink` and
  termlib's `onHyperlinkClick` give no position, so `hit(forTarget:)` /
  `forTarget` judge EVERY run carrying the target (one label hiding it ⇒ confirm),
  and a target no run carries is implicit only if its text is on screen.
  `TerminalLinkResolver` (Swift, CodeRelayClient — hence its SwiftTerm dependency)
  and `TerminalLinkLookup` (Kotlin `terminal`) are the two lookups.

### Date Encoding Caveat

The WebSocket server uses default `JSONEncoder` (Double timestamps). The Admin HTTP API uses `.iso8601`. Do not mix encoders between these two paths.

### TLS Support

`WebSocketServer` supports optional TLS via NIO-SSL. When `tlsCert` and `tlsKey` are set in config, an `NIOSSLServerHandler` is inserted at the front of the channel pipeline before HTTP handlers. Without TLS config, the server runs plain WebSocket. TLS minimum version is 1.2.

The iOS/macOS apps scope plaintext `ws://` to RFC1918 / loopback / `.local` / link-local via `NSAllowsLocalNetworking` in Info.plist. Tailscale CGNAT (`100.64/10`), IPv6 ULA, and public hostnames require TLS (`wss://`) — ATS does not support CIDR-based allowlists, so this is enforced by Apple at the platform layer. See README "When TLS is required".

### PTY Sessions

`PTYSession` is an actor that uses `forkpty` via `CPTYShim` to spawn an
interactive zsh login shell. Several non-obvious invariants are load-bearing
here — the `FD_CLOEXEC` master flag, the out-of-actor fd-liveness lock, the
ancestor-path walk, and the **session**-wide reap in `PTYSessionReap.swift`
(`pid ⊂ group ⊂ session`; a group kill misses zsh's job-control groups). See
`Sources/CodeRelayServer/CLAUDE.md` before touching any of it.

### Terminal Queries (answered server-side)

Terminal queries in the PTY stream are answered by the server's own
`TerminalScreenModel` and stripped from everything client-bound
(`TerminalQueryFilter`), so no device ever answers one a WebSocket round trip
late and lands the reply as typed text at the prompt. See
`Sources/CodeRelayServer/CLAUDE.md`.

### NIO ↔ Swift Concurrency Bridge

`ChannelHandlerContext` is not `Sendable`. To use it inside `Task` blocks, wrap it in `UnsafeTransfer` (defined in `UnsafeTransfer.swift`) and only access `ctx.value` inside `eventLoop.execute { }`. Both `RelayMessageHandler` and `AdminHTTPHandler` use this pattern.

### Config Validation

The accepted port bound lives in exactly one place: `RelayConfig.portRange`
(1024–65535). All three checks below derive from it rather than restating the
literal — `config validate` had drifted to 1–65535 and reported privileged ports
as valid. Note nothing re-checks the range at **startup**: `main.swift` binds
whatever `config.json` holds and dies on the bind error.

Two-layer validation:
- **CLI client-side** (`ConfigSetCommand`): rejects unknown keys, out-of-range ports, invalid log levels, negative `maxSessionsPerToken`, and unreadable `tlsCert`/`tlsKey` paths before shipping to the admin API. The switch matches on `(key, ConfigValue)` pairs, so a **non-numeric** port infers as `.string`, misses the `.int` case, and falls through to the server to reject — client-side type checking is a fast path, not a guarantee.
- **Server-side** (`AdminRoutes.applyConfigValue()`): the authority. Ports must be in `RelayConfig.portRange`, `scrollbackSize` >= 1024, `detachTimeout` >= 0, `maxSessionsPerToken` >= 0, `logLevel` one of trace/debug/info/warning/error; push bools (`pushEnabled`/`pushNotifyOnFinished`/`apnsUseSandbox`) must parse as bool, and `apnsKeyPath`/`fcmServiceAccountPath` must be readable regular files.

`coderelay config validate` is a third, **narrower and server-dependent**
check: it fetches `/config` over the admin API (so the service must be running)
and verifies only the two ports plus `wsPort != adminPort`. Two deliberate
details:
- A **non-numeric** port is reported as an error rather than skipped. This is defence in depth, not a reachable bug: `/config` encodes a typed `RelayConfig` with `UInt16` ports, so the wire never carries a non-numeric value — though it can still carry an out-of-range one like 80.
- An out-of-range port is still *returned* to the caller, so a `wsPort == adminPort` collision surfaces in the same pass instead of only after the range error is fixed.

The CLI's `ConfigValue.infer(from:)` handles type coercion from string arguments. `ConfigManager.load()` returns `RelayConfig.default` (logging to stderr) when `config.json` is corrupt, so a bad edit never takes launchd down.

### App Architecture (iOS + macOS)

Both apps share `SharedSessionCoordinator` (in CodeRelayClient) for session lifecycle, recovery, naming, and ownership. Platform subclasses add only platform-specific glue (iOS uses `scenePhase`; on macOS the wake/network observers belong to `MainWindow`, which fans them out through the hub below).

**Multi-server (macOS, iOS, Android and Linux; spec `docs/superpowers/specs/2026-10-28-multi-server-sessions-design.md`).**
`ServerHub<Slot>` (CodeRelayClient/Hub) owns one per-server coordinator per
**enabled** bookmark and the single global `activeRef: SessionRef` (bookmark
id + session id — never the server instance id). Coordinators are unchanged
except four additive hooks (`ownershipKeyPrefix`, `detachActive()`,
`serverIdentity`, `isAuthRejected`); the hub reaches them through
`ServerSlotCoordinating`, so hub tests run against a scripted fake. A
cross-server switch awaits a bounded `detachActive()` on the previous
coordinator before attaching (one attachment across all servers); every
selection path bumps `selectionGeneration` and re-checks it after each `await`,
so an overlapping select can never re-attach a superseded choice, and the
coordinator's own `attachEpoch` stops an attach that began before a
`detachActive()` from publishing. The hub **mirrors** the coordinator: ⌘W,
terminate, a stolen session, a failed resume and the QR
scanner move `activeSessionId` without the hub, and `reconcileSelection`
follows them (otherwise the stale highlight made the row un-reselectable). An
offline server keeps its cached rows; selecting one stores the single
`pendingRef` (always equal to `activeRef`, replaced by the next selection) and
triggers that server's recovery; it is applied when a live list proves the
session still exists. A row whose server has no coordinator and is not getting
one is refused with a notice before any state moves; disabled sections keep
their cached rows but are not selectable. Slot start and foreground/wake/network
fan-out run **concurrently**, each after its own 150 ms stagger — a dead relay's
handshake never delays the next — and `stop()`/cancellation make the remaining
builds no-ops. `focusCoordinator` (active, else the only enabled, else the first
live) drives the single-server surfaces when nothing is selected. Disabling or
removing a server unregisters push on it first; slots built later receive the
last synced push settings; `reloadBookmarks` enforces the cap of 8 on bookmarks
saved enabled by add/pair. Deep links
(`SessionDeepLink`, scheme `coderelay`, optional `?server=<instanceId>`) route
instance id → unique session → single server's remote attach → not found.
`HubMigration` runs once: only the previously last-used bookmark stays enabled.
`ServerStatusChecker` polls only **disabled** bookmarks; the live connection is
the status for enabled ones. `CODERELAY_HUB_SEED=1` (DEBUG, macOS and iOS) seeds
three canned bookmarks in an isolated defaults suite for screenshot verification.
On iOS `CodeRelayApp` owns the hub (`IOSServerHubFactory`, migration key
`lastConnectedServerId`); `WorkspaceView(hub:)` is the root, `ServerListView(hub:)`
the management sheet (presented automatically while no server is enabled), the
sidebar renders `ServerSectionHeader`s over the unchanged tiles, and the tab strip
numbers sessions across servers (`SessionTabStripModel`); `scenePhase → .active`
and `NetworkMonitor.connectivityRestored` fan out through
`hub.handleForegroundTransition`, so the iOS coordinator no longer calls
`startNetworkRecovery()`. `SharedSessionCoordinator.connectionState` is
`@Published` (mirrored from `connection.$state`) — computed, it fired no
`objectWillChange`, so without a subclass mirror the hub never saw a dropped socket.
The Kotlin clients share one port in `core-session`
(`relay.session.hub`: `ServerHub`, `ServerSlot`/`CoordinatorServerSlot`,
selection and deep links in `ServerHubSelection.kt`, `HubMigration`) plus the
coordinator hooks `connected`/`serverIdentity`/`isAuthRejected`/`detachForHub`
(attach epoch) and namespaced `SessionOwnershipStore`s. Android owns the hub in
the activity-retained `HubViewModel` (survives rotation and the fold's display
switch; `MainActivity` hands every session link — push taps included — to
`hub.handleDeepLink`, which waits for the first start); Linux builds one per
process in `createLinuxHub` (`Main.kt`). The shared `WorkspaceScreen(hub)`
(`feature-workspace`) renders `HubSidebar`/`HubTabs` over the unchanged pane;
tab keys are `SessionRef` strings (a non-Bundle key crashes Android's lazy
layouts). `ServersScreen(viewModel, hub)` is management with Enabled switches;
the Attach sheet goes through `hub.attachRemote` so another server is detached
first. On every client the Attach sheet lists **every live server's** attachable
sessions (`hub.attachableSessions()`, fetched concurrently, grouped under server
headers when there is more than one) and attaches on the row's own server.
There is no Auto Connect setting.

**Session takeover notices** (spec `docs/superpowers/specs/2026-10-31-session-takeover-notices-design.md`; all four clients). Each coordinator diffs every session-list application against a per-server persisted baseline (token-stamped, discarded silently on token change; **diff-only, never renders**). The `.enable`/`ENABLE` reason is silent and clears the baseline before the dial. A steal reports only if the id was still in the baseline or still listed (no double reports); a local terminate removes the id from the baseline before the send. Losses go to the hub-level `SessionLossCollector`: dedupe per batch, 120 s repeat suppression, 1 s live debounce, nesting holds (epoch); the fan-out hold closes when every slot's `awaitPassFinished()` returns or after 10 s, never blocks callers, and `stop()` resets. The Mac app attaches `sessionLossAlert(_:isTopmost:onOK:)` to the root and every sheet's content, enabled only on the topmost presenter. iOS hosts it — and every other workspace alert — in `AlertOverlayWindow`, a pass-through window above the app, because a sheet requested on a presenter while an alert there is still animating in wedges that presenter for good (the dead sidebar button on iPhone Duo; `AlertOverlayWindowTests`). Its binding setter ignores `false`, so an unread alert survives a presenter change and only OK (`hub.dismissTakenAlert()`) clears it; a batch landing while it is up merges into it (both platforms). Android/Linux show one root `AlertDialog` in `HubWorkspaceScreen` outside `key(slot)`. In Kotlin `LostSession`/`SessionBaseline` live in core-protocol (`relay.protocol`) to avoid a storage-session cycle, with typealiases in `relay.session.hub`.

**Session-loading sheet.** Opening a session is black until the replay is
delivered in one batch (see "Scrollback replay"), which on a slow link is
seconds. `switchToSession` (also when a cached terminal skips the replay) and
the session-name reload (`reloadTerminalFromServer`) publish
`SharedSessionCoordinator.sessionLoadPhase` (`SessionLoadPhase`: connecting →
authenticating → loadingSessions → attaching → loadingHistory(bytes) → nil) from
their first line; recovery publishes `isRecovering`/`recoveryPhase` instead
(`RecoveryController` sets the load phase to nil). `SessionLoadingPresentation`
+ `SessionLoadingSheetModel` (CodeRelayClient/Views) turn those into ONE bottom
sheet both apps present (`SessionLoadingSheet`: step text, and the **bytes loaded
as the largest text**, a literal "0 KB" from the first phase), held at least
600 ms so an instant switch does not flicker, while the terminal fades to black
behind it (`terminalLoadingCover`). When the phase clears — on the first visible
frame of a replay, or right after a replay-skipping resume returns — a load that
ended with a session attached and nothing failed shows **"Ready"** next to the
final byte count (a checkmark replaces the spinner) for `readyDwell` (0.6 s),
then sheet and blackout lift together; a session already in sync therefore reads
"0 KB → Ready" instead of a counter that never moves. A failed load
(`lastLoadFailed`, set at the top of every failure branch before the phase
clears, or a pending error alert) and a cancelled reconnect never say Ready. The handshake's connecting/authenticating/loadingSessions phases raise
the sheet only while a session is attached or pending restore
(`expectsSession`), never for a bare launch against a slow host. The model is
also the one enforcer of "never stays up": a presentation unchanged for 15 s
(`stallTimeout`) lowers the sheet until progress resumes, covering a replay that
never delivers and an RPC chain parked behind a slow reply; the view model's
5 s backstop covers the reload path only. The sheet is hosted on the workspace
view, NOT on the per-coordinator child (which is re-keyed on a cross-server
switch), and on iPhone the sidebar sheet steps aside before it or the
management sheet presents (one sheet per presenter). This sheet is the only
loading UI on every platform: the Kotlin clients share
`SessionLoadingPresentation`/`SessionLoadingSheetModel` in `core-session` and
`SessionLoadingSheetHost` in `feature-workspace`, hosted by `WorkspaceScreen(hub)`
above the per-server pane. The phase is set by
`SessionHandshake` (only while `activeSessionId == nil` — never over a live
pane), by `switchToSession`/`attachRemoteSession`/`createNewSession`, and is
driven to `loadingHistory` and then cleared by two `TerminalViewModel` hooks the
coordinator installs in `wireTerminalOutput`: `onReplayProgress` (cumulative
buffered bytes) and `onReplayDelivered` (fires once on either flush path — the
first visible frame). It describes the ACTIVE session only; recovery clears it
because the Reconnecting sheet has its own phases; `pendingRestoreSessionId`
stops the handshake from blanking it between "Loading sessions…" and the F3
restore's "Attaching…". The Kotlin clients mirror it one-to-one:
`relay.session.SessionLoadPhase`, `SessionCoordinator.sessionLoadPhase` +
`lastLoadFailed`, `TerminalSessionVm.onReplayProgress/onReplayDelivered`, and the
shared Compose sheet above.

**iOS: a one-finger swipe is a wheel report while a program tracks the mouse, and
the scroll view's own gesture otherwise.** `RelayTerminalView.mouseModeChanged`
overrides SwiftTerm's (never calling `super`) and swaps its pan for ours. Three
facts make that the fix rather than a preference:

1. Claude Code runs in the **alternate screen buffer** (`CSI ?1049h`), which has
   no scrollback by definition. `contentSize.height` is then `rows * cellHeight`,
   so the `UIScrollView` a `TerminalView` *is* has nothing to scroll and a swipe
   only rubber-bands. The viewport was never the thing that moves — the agent's
   own transcript is.
2. What the agent listens for is a **wheel report** (buttons 4/5, SGR-encoded
   under `CSI ?1006h`). macOS's `scrollWheel` already sends these, which is why
   the Mac app scrolls the same session fine; iOS has no wheel event source, so
   nothing ever sent one. Verified against a live `claude` in a probe PTY: SGR
   wheel moves the transcript, X10 encoding / PageUp / shift+PageUp do not.
3. SwiftTerm's own `mouseModeChanged` installs a pan reporting the drag as
   press → motion → release. #586 (in the 1.13 → 1.15 bump) changed iOS drags
   from button 1 to button 0, turning that into a *selection* drag — a swipe
   highlighted text and the agent answered "copied 393 characters to clipboard".

So `sendWheel(travel:at:)` banks sub-row finger travel and emits whole notches at
the cell under the finger, and the pan is armed **only** while `mouseMode != .off`
— a disabled recognizer never enters the gesture graph, so in a plain shell the
`require(toFail:)` costs the real local scrollback nothing. Two traps: do not
"simplify" this to `allowMouseReporting = false` (the tap handlers consult that
flag separately and a tap is a click the user wants sent), and do not port macOS's
alt-buffer arrow-key fallback using a "nothing to scroll locally" proxy — that
predicate is also true for an empty *normal* buffer, where it would send arrow
keys to zsh and recall shell history.

`gestureRecognizerShouldBegin` is `UIView`'s hook, not the delegate's; the two
share a selector and `UIScrollView` implements it for its own pan, so every other
recognizer must fall through to `super`. Guarded by
`CodeRelayAppTests/TerminalSwipeScrollTests`.

**Android applies the same rule by a different mechanism.** termlib 0.1.0 has no
mouse path (libvterm's `vterm_mouse_button` is not even linked into its `.so`)
and does not surface `VTERM_PROP_MOUSE`, so `TermlibTerminalEngine` mirrors the
program's DECSET 1000/1002/1003 (+1006/1015 encoding) off the output stream with
`relay.terminal.MouseTrackingTracker` and encodes the reports itself
(`WheelReport`, `WheelTravelBank` — same bytes SwiftTerm emits). The gesture
cannot be taken from termlib by a modifier: its machine starts with
`awaitFirstDown(requireUnconsumed = false)`, so consumed moves leave it
"undetermined" and its 400 ms long-press then selects text while its release
raises the keyboard. `TerminalHost` therefore composes a **sibling overlay**
(`WheelSwipeOverlay`) above the terminal *only while tracking is on*; Compose
dispatches a pointer to the topmost hit sibling only, so termlib sees no touch in
that mode and keeps every gesture (local scroll, pinch, long-press selection) in
a plain shell. Trade-off: no long-press selection while a program tracks the
mouse. Upstream connectbot/termlib#259 does this inside termlib; when it ships,
delete the overlay and tracker in favour of a version bump. Verified on an
emulator: with tracking on a swipe reaches the PTY as `CSI < 64|65 ; col ; row M`
at the initial-touch cell; with it off the same swipe scrolls termlib's local
scrollback and types nothing.

**Left-edge swipe opens the session list.** A strip along the left edge (20 pt
iOS, 20 dp Android; on Android a centred 200 dp band registered with
`systemGestureExclusion`) owns touches that start in it, so terminal swipes
elsewhere are untouched. On Android `edgeSwipeOpen` observes from the parent in
the Initial pass (touch only) and consumes only after a >=40 rightward,
horizontal-dominant drag fires; the decision is `EdgeSwipeLogic` /
`EdgeSwipeRule`.

### Connection Health & Quality Monitoring

`RelayConnection` maintains connection health via application-level ping/pong (`ClientMessage.ping` → `ServerMessage.pong`) on a 10-second interval. This exercises the full JSON message path rather than relying on WebSocket-level pings (opcode 0x9), which are silently dropped by some network configurations.

- **RTT tracking**: Sliding window of 6 measurements → `ConnectionQuality` enum (excellent/good/poor/veryPoor/disconnected) based on median RTT + success rate. All RTT append + window-cap + failure-counter bookkeeping is centralized in the private `recordRTT` helper — every call site is guaranteed to enforce the cap
- **Death detection**: 3 consecutive ping failures triggers `onSendFailed`, which the coordinator handles via `handleForegroundTransition`
- **RPC timeout is a death signal too**: an `sendAndWaitForResponse` timeout marks the socket desynchronized *and* calls `connection.markConnectionDead()` in the same breath, both guarded by `connection.generation == sentGeneration` so a timeout belonging to an already-replaced socket cannot kill the live one (commit `7b394f2`). Poisoning a socket and giving it up are one event: marking without replacing was a 16-minute silent wedge, because pings are not RPCs, so the keepalive kept succeeding and both repair paths test the transport
- **After a reconnect, list first, then re-attach**: `restoreSession` hands the new socket to the `.wake` handshake, which re-attaches the on-screen session (`activeNeedsReattach`) only if the fresh list still carries it, and drops it from the pane otherwise. A device back from background/sleep is exactly the one whose session another device may have taken; resuming first got an ownership error whose branch skipped the list refresh, so the stale strip stayed up (`RecoveryRestoreListsFirstTests`). Kotlin mirrors it: `RecoveryController.restoreSession` runs `fetchSessions` (the WAKE handshake, which drops an unlisted on-screen session) before `resumeActive`, and resumes only while `needsRestore()`
- **Recovery ownership**: Only the coordinator (`SharedSessionCoordinator`) drives recovery. `forceReconnect()` deliberately does NOT enable auto-reconnect to prevent competing recovery loops
- **Recovery defer idempotency**: `handleForegroundTransition` uses a single outer `defer` guarded by `if isRecovering`. A mid-flight cancellation at any `await` (e.g., inside backoff sleep) still clears `isRecovering`, `suppressAllViewModelSends`, and `lastRecoveryEndedAt`. Without this, a cancelled recovery could strand `isRecovering=true` and permanently block future recoveries
- **Alive short-circuit**: If the connection is already alive when foreground fires (scenePhase `.active`, rotation, notification), transition skips the recovery path entirely and only calls `fetchSessions()`
- **Pong routing**: Pongs are intercepted via a dedicated `pendingPongContinuation` in `handleWebSocketMessage`, not through `onServerMessage`, so they don't conflict with `SessionController.sendAndWaitForResponse`

### Server-Side Activity Monitoring

The server monitors all PTY output continuously (even for detached sessions) via
`SessionActivityMonitor`, pushing `sessionActivity` messages to clients. See
`Sources/CodeRelayServer/CLAUDE.md` for the poll-cadence invariants and the
hook-based state authority (F6).

### Observer Cleanup (Server)

`SessionManager`'s observer dictionaries (`stateObservers`, `activityObservers`) are normally cleaned by `cleanupSession()`. A background task in `main.swift` purges entries every 30 min as a safety net for handlers that die without cleanup (crash, panic): an entry goes only when it is older than 1 h **and its connection is gone** (`isAlive`, the channel's `isActive`, passed by `RelayMessageHandler` at registration). Never by age alone — that purge cut every connection that stayed up past an hour off from all four pushes (activity, `session_stolen`, `session_ended`, rename; the log line was "Purged 4 stale observer(s)"), so a Mac kept showing a session an iPhone had already attached. Without the purge, observer entries grew unbounded.

### Graceful Shutdown

`main.swift` races `sessionManager.shutdown()` against a 10 s timer and force-exits with a log line on timeout rather than hanging on a stuck PTY. Final `wsServer`/`adminServer`/`eventLoopGroup` teardown uses `try?` so timeouts propagate to exit. `TokenStore.flushIfDirty()` cancels its 30 s sleep-then-flush task up-front (before writing) to avoid leaving a dangling Task after shutdown.

### Memory Bounds

Named caps across the stack:
- `RelayMessageHandler.maxInflightOutputBytes` — 2 MB inflight WebSocket-write per session (backpressure)
- `RelayMessageHandler.maxTextFrameSize` / `maxBinaryFrameSize` — 10 MB each (images are base64-in-JSON)
- `RingBuffer` — `scrollbackSize` bytes (config, default 512 KB)
- `RelayConfig.scrollbackOverrideRange` — 100,000-2,000,000 bytes, the range a client may request per-session via `session_create`'s `scrollbackBytes`, clamped not rejected
- `PTYSession` pending-write queue — 4 MB
- `TerminalScreenModel.maxResponseBytesPerFeed` — 4 KB of terminal-query answers per PTY read (so a query flood can't evict real keystrokes from the queue above)
- `RateLimiter.maxTrackedIPs` — 10 k (LRU-evicts oldest 10 % on overflow). Bounds how many IPs are tracked; `recordFailure` separately retains only the `maxAttempts` most recent timestamps **per** IP, dropping the oldest so the window still slides forward with a sustained attack. Without that second bound one IP failing in a loop grows its array for the whole window, and `cleanup`'s `removeFirst()` is O(n²) in that length — on an actor every other caller serializes behind
- `LogStore` — compacts at 5 % overshoot above `maxEntries` (not +1000)
- `AdminHTTPServer.maxRequestBodyBytes` — 64 KB (returns 413)
- `TerminalViewModel.pendingOutputByteLimit` — 4 MB client-side (logs once-per-session on first drop)
- `SharedSessionCoordinator` terminal-cache — LRU-bounded at 8 sessions
- `PushRegistrationStore` — `maxPerToken` (20) + `maxTotal` (5 k) registrations, TTL-reaped (90 d), atomic `0o600` write
- `PushDispatcher` — `previousSessionState`/`lastRevision` capped at 4 k sessions, debounce map at 2 k groups (age-reaped)
- `PushHTTP` — 64 KB response-body cap, 10 s request timeout, ≤2 retries; APNs/FCM provider-token caches ~50/55 min
- `RelayMessageHandler.maxPushMutations` — 20 registration mutations per connection (abuse bound)
- `KeyDecoder` text run / `DraftTracker.maxScalars` — 16 384 scalars; overflow clears the mirror (a 10 MB client frame is decoded and applied inline on `PTYSession.write`). `KeyDecoder.maxCSIParameterBytes` (64) and `maxStringSequenceBytes` (1 024) bound a single escape sequence

### Push Notifications

Off by default (`pushEnabled=false`); device tokens are still accepted + stored so enabling later needs no reconnect. Pipeline: client `register_push_token` (platform/token/deviceId + per-device `enabled`/`notifyOnFinished`) → `RelayMessageHandler` (validated, rate-limited) → `PushRegistrationStore` (per-relay-token, capped, TTL-reaped, `0o600`) → a **global** `SessionManager` activity observer → `PushDispatcher`. The dispatcher does **per-session ordered edge detection**: `ActivityEvent`s carry the state at the edge and flow through an `AsyncStream` (single consumer), with a per-session revision guard, so a fast `working→blocked→idle` burst never loses the blocked edge and one session finishing fires even when a sibling stays `working`. It coalesces one push per `(token, workspace-group)` (debounced), keyed on a **hashed** collapse id (`ws_<sha256-prefix>` — never the raw host path), body/deep-link derived from the F2 rollup. Delivery: `APNsClient` (ES256 JWT/HTTP2, `Crypto`) and `FCMClient` (service-account RS256 → OAuth v1, `_CryptoExtras`) via the bounded/retrying `PushHTTP` (`AsyncHTTPClient`); a 410/`UNREGISTERED` result purges the dead token. Clients decide register-vs-update-vs-unregister via the shared `PushRegistrationController` (Swift + Kotlin) and send on connect / token rotation / settings change; taps route a `coderelay://session/<uuid>` deep link.

**Human/portal setup (required for real delivery):**
- **iOS/macOS:** enable the Push Notifications capability on the App ID in the Apple Developer portal (a signed build fails without the capability on the profile). Upload an APNs auth key (`.p8`) and set `apnsKeyPath/apnsKeyId/apnsTeamId/apnsBundleId`. **The entitlement key differs by platform:** iOS reads `aps-environment`, macOS reads `com.apple.developer.aps-environment` — with the iOS key in `CodeRelayMac.entitlements` Xcode silently dropped it, every Mac build shipped with no push entitlement and `registerForRemoteNotifications` failed quietly (zero Mac registrations, fixed 2026-11-22). **The APNs environment is per device:** each app reads `aps-environment` from its own embedded profile (`APNsEnvironment`; no profile on an App Store / TestFlight iOS build = production) and sends it as `register_push_token`'s optional `sandbox`; the relay picks `api.sandbox` / `api.push` per registration. `apnsUseSandbox` is only the default for clients that omit it — one relay-wide switch could serve only one kind of build, and a token sent to the wrong endpoint gets `BadDeviceToken`, which the relay treats as dead and purges. Every delivery outcome is logged under category `push`.
- **Android:** shipped. `google-services.json` is tracked in `CodeRelayAndroid/app/`, the `com.google.gms.google-services` plugin is applied (`app/build.gradle.kts`), `RelayFirebaseMessagingService` is registered in `AndroidManifest.xml`, and `POST_NOTIFICATIONS` is requested at runtime (API 33+). Note the Gradle plugin *requires* the JSON — removing it breaks the build. Server side: set `fcmServiceAccountPath` + `fcmProjectId`.
- Secrets (`.p8`, service-account JSON) are server-only, never logged (`PushHTTP.redact` strips `bearer` tokens); device push tokens persist `0o600`.

### Key Pattern: sendAndWaitForResponse

`SessionController.sendAndWaitForResponse()` installs a response handler **before** sending the message (not after) to avoid a race condition where the server response arrives before the handler is in place.

**Corollary — a fire-and-forget request must never be answered with `.error`.**
Replies carry no request ids, so a waiter can only correlate on the response
*type*, and `error` is a legal reply to every request: every waiter's match set is
`expected ∪ {"error"}`. An `.error` produced by a request nobody is awaiting
therefore resolves whichever RPC is in flight, and that waiter cannot reject it.
`resize`/`refresh`/`paste_image` and binary terminal input are all
fire-and-forget, so the server answers none of them when unattached
(`handleRefresh` logs at debug; `handleResize` defers the grid into
`pendingGrid` and logs at debug; `paste_image` uses its own
`.pasteImageResult(success: false)` — the rule is about the reply *type*, not
about staying silent). `detach` keeps its `.error(400, "No session attached")`: it
has a real waiter. Full rationale at the top of
`Sources/CodeRelayServer/Network/SessionRequestHandlers.swift`.

Clients enforce the same thing from the other end, for servers that predate the
above: `SessionController.isForeignError` (Swift + Kotlin) refuses to let an
`.error` whose message is exactly `"No session attached"` resolve any waiter
other than `detach`'s. Deliberately one exact string — dropping anything
*unrecognized* would hang the waiter to its 10 s timeout, and a timeout poisons
the socket (`desyncedGeneration`) **and tears it down**
(`markConnectionDead()`, generation-guarded — see "Connection Health"), which is
worse than surfacing a wrong error.

### Removed features: speech input and the prompt optimizer

Neither ships any more; what is left is the one-launch-at-a-time cleanup of
what they stored on devices.

- **Prompt optimizer** (the "magic wand", removed in server 0.3.45 / iOS 1.5 /
  Mac 1.2): gone from the wire protocol (`optimize_prompt`, `replace_prompt` and
  their results), the relay (`Prompt/`, the `promptOptimizer*` config keys,
  `POST /optimizer/try`, `coderelay optimizer try`) and every client.
  `auth_success.capabilities` stays as an optional extension point; no relay
  sends one. A `config.json` that still holds `promptOptimizer*` keys loads
  normally and loses them on the next save. Each client scrubs the optimizer's
  device settings (`shareScreenWithOptimizer` and the optimizer shortcut's
  `recordingShortcut*` keys) on **every** launch — removing an absent key is a
  no-op, so there is no done flag: `AppSettings.removeOptimizerSettings` (iOS,
  macOS), `AppSettings.removeOptimizerSettings()` second in `runMigrations()`
  (Android), the construction-time prune (Linux). On iOS the floating control
  over the terminal is now the keyboard show/hide button alone; Android has no
  floating control; Mac and Linux lost the toolbar button and the shortcut.
- **Speech input**: voice is the OS's own dictation into the terminal.
  `SpeechRemovalMigration` scrubs the old settings, the Bedrock keychain item
  and **both** model directories once per install — the old `SpeechModelStore`
  folder *and* WhisperKit's `Documents/huggingface` download base, which is
  where the Whisper weights actually landed (it was called with no
  `downloadBase`). Linux's `AppSettings` prunes the five speech preferences
  (`smartCleanupEnabled`/`promptEnhancementEnabled`/`bedrockRegion`/`continuousListeningEnabled`/`wakeWord`)
  written by builds ≤ v0.3.25 at construction, with no completion flag; the
  Bedrock keyring entry is scrubbed at launch (`TokenStore.deleteBedrockToken()`,
  off the AWT thread). Android's `:speech` module, `ml/` tooling and
  `RECORD_AUDIO` permission are gone; `AppSettings.removeSpeechSettings()` runs
  on every launch (idempotent, no completion flag): the Bedrock secret is
  deleted first and off-main, then the six DataStore keys, each half
  independently guarded — and it is literally the first thing `runMigrations()`
  does, so a corrupt DataStore cannot hold the secret hostage.

## Configuration

Config stored in `~/.coderelay/config.json`. Default ports: WS=9200, Admin=9100. On this dev machine, admin port is configured as 9100.

**Config keys**: `wsPort`, `adminPort`, `detachTimeout`, `scrollbackSize`, `tlsCert`, `tlsKey`, `logLevel`, `maxSessionsPerToken` (default 50, 0 = unlimited), `bindAll` (default `true` — WebSocket server binds `0.0.0.0` and accepts connections from any interface. Set `false` to restrict to `127.0.0.1`. When `true` without TLS, startup logs a warning because tokens travel in the clear). `serverName` (optional; the relay's display name sent in `auth_success`/`pair_success` and shown by `coderelay status`; sanitised like a pairing label — control characters stripped, 60 scalars; default is the macOS computer name, else the kernel host name, without `.local`/`.localdomain`; **read once at startup**, so `config set serverName` needs a restart). **Push (all off/nil by default):** `pushEnabled`, `pushNotifyOnFinished` (server-wide default; per-device pref overrides), `apnsKeyPath`/`apnsKeyId`/`apnsTeamId`/`apnsBundleId`/`apnsUseSandbox`, `fcmServiceAccountPath`/`fcmProjectId`. See "Push Notifications" above.

App-side (not in `config.json`, stored via `@AppStorage`): `terminalScrollbackLines` (per-app, default 5000, max 25000). The server's `RingBuffer` still replays anything that falls off this edge on reattach. `terminalBufferSize` (bytes, default 500,000, slider range 100,000–2,000,000) is the per-session server-side `RingBuffer` size requested at session creation via `session_create`'s `scrollbackBytes`; it is sent only after the user has moved the slider at least once (a sibling `hasCustomTerminalBufferSize` flag, or the Kotlin clients' key-presence equivalent) — until then the client omits the field so a relay configured with a bigger `scrollbackSize` keeps benefiting from it automatically (see "Accepted trade-off" in the scrollback-buffer design doc).

## Device Pairing (F11, second half)

The other F11 half is Clipboard Bridging (OSC 52), above.

`coderelay setup` mints a **single-use pairing code** (8 chars Crockford
Base32 = 40 bits, 5-minute TTL) via `POST /pair/create` on the localhost-only
admin API, and renders it as a terminal QR encoding
`coderelay://pair?host=&port=&tls=&code=`.

The device redeems it **pre-auth** over the WebSocket: `pair_request` →
`pair_success{token,tokenId,label}` → then the normal `auth_request` with the
minted token, all on one socket inside the existing 10 s auth timer. Pairing
never sets `isAuthenticated`; the client authenticates with the token it just
received, so there is exactly one path to an authenticated connection.

- `PairingCodeStore` is **in-memory and injected with no default parameter** —
  it is constructed once in `main.swift` and shared by the admin route (mint) and
  every `RelayMessageHandler` (redeem). A defaulted parameter would give each
  connection an empty store and no code would ever redeem.
- A bad code is a `RateLimiter.recordFailure(ip:)`, identical to a bad token
  (10 attempts / 60 s as `main.swift` configures it), plus a per-connection cap
  of 3 mirroring `maxAuthAttempts`.
- **The block is checked twice, and the second one is the gate — don't "dedupe"
  it.** `handlerAdded`'s check is only a fast path: `await isBlocked` is a
  suspension point, so a client that pipelines its first frame behind the HTTP
  upgrade has it delivered to `channelRead` before that check can close the
  channel — which handed a blocked IP one free credential check *per
  connection*, on a surface where connections cost nothing. The authoritative
  checks therefore live inside `handleAuth` and `handlePairRequest`, in the same
  async context that validates the credential, with no suspension between the
  verdict and its use. Pairing's runs **before** `redeem` so a blocked caller
  cannot burn a pending single-use code the real device still needs. A
  successful auth calls `reset(ip:)`, clearing the budget. Guarded by
  `RelayMessageHandlerTests` and `PairRequestHandlerTests`.
- The minted token is labeled `"<device> (paired)"` so it is revocable per device,
  unless the operator passed `setup --label`, in which case that label is used
  verbatim. Either way the label is sanitised identically on both paths
  (`AdminRoutes.handlePairCreate` and `RelayMessageHandler.handlePairRequest`):
  control characters and newlines stripped, capped at 60 scalars — a label reaches
  `TokenStore` and the log, so a `\n` in it could forge log lines.
- `PairingURL` + `PairingCode` live in CodeRelayKit and are shared with all
  three clients — validation of hostile QR input happens in one tested place.

### Service manager awareness

Two launchd managers can own the server: `sh.brew.coderelay` (from
`brew services`; `homebrew.mxcl.coderelay` on an old Homebrew) and
`com.coderelay.server` (from `coderelay load`). They must never both exist — both
would bind `wsPort`. `ServiceManagerDetector` resolves the owner and every
service command nudges with the correct command instead of driving the wrong
label; `load` refuses to create a second manager unless `--force` is passed.
Only `status`/`health` go through the admin HTTP API; the other service commands
drive a launchd label, so they need the detector to pick the right one.

On **Linux** the equivalent is `SystemdUnitDetector`: one unit name
(`coderelay.service`) with up to two files — packaged
(`/usr/lib/systemd/user/`) and CLI-written (`~/.config/systemd/user/`). Both
existing is *not* a hazard, because systemd's search path makes the user unit
shadow the packaged one, so only one process ever binds the port; the detector
only has to know whose file it is so `unload` never deletes the package's copy.

### Linux platform seams

The macOS-only surfaces and their Linux replacements (full table in
`docs/linux-server-spec.md` §3):

- **PTY process introspection** — `pty_shim.c` (Darwin sysctl/libproc) and
  `pty_shim_linux.c` (`/proc`) implement the same `pty_shim.h`. The reap stays
  session-scoped (`getsid(2)`) on both.
- **Session shell** — macOS spawns `login -fp`; Linux execs the account's own
  shell as `-<shell>` (`LoginShell`), since `login` needs root. The shell is
  resolved before `forkpty` (getpwuid is not fork-safe).
- **Clipboard** — `MacClipboardService` (NSPasteboard) vs `LinuxClipboardService`
  (`wl-copy`/`xclip` on stdin), chosen by `DefaultClipboardService.make()`. A host
  with no clipboard at all (headless Linux) is not a failure: `ImagePasteRouter`
  falls back to `PastedImageStore`, which writes the PNG under
  `~/.coderelay/pastes/` and pastes its path via `PTYSession.pasteText`
  (bracketed only when the program asked for it).
- **Random/logging/QR** — `SecureRandom` (SystemRandomNumberGenerator) replaces
  `SecRandomCopyBytes`; `RelayLogLevel` replaces `OSLogType` (os.Logger kept
  under `canImport(os)`, stderr → journald on Linux); `TerminalQRRenderer` uses
  CoreImage on macOS and `swift-qrcode-generator` (Linux-only dep) otherwise.
- **Integration tests** — the 20 tests that drive the server through
  `CodeRelayClient` are macOS-only; `TestWebSocketClient` (raw NIO) re-runs the
  same scenarios on both platforms (`WireIntegrationTests`,
  `WireRequestReplyTests`).
- **Caveat**: `FileManager.homeDirectoryForCurrentUser` reads the passwd
  database on Linux, not `$HOME` — so a unit's `Environment=HOME=` does not
  redirect `~/.coderelay`. Desirable here (the service always uses the real
  user home), but do not rely on `$HOME` to relocate config in a test.

<!-- code-review-graph MCP tools -->
## Linux client (`CodeRelayLinux/`)

A Compose Desktop (JVM) client for Arch/Omarchy that **compiles the Android
client's Kotlin sources in place** — `core-protocol`, `core-net`,
`core-session`, `terminal`, and the three `feature-*` screen modules are read
from `CodeRelayAndroid/` via `srcDirs` (spec AD-2). There is one copy of each
shared file on disk, so an Android-side edit is a Linux build input:
`linux.yml` triggers on both trees, and a shared-screen change must keep both
builds green. Build with `JAVA_HOME` pointing at a JDK 21 at `/opt/homebrew/opt/openjdk@21/libexec/openjdk.jdk/Contents/Home` (not on `PATH`), and `cmake` (the Android modules require a JDK 17 at `/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home`):

```bash
cd CodeRelayLinux && ./gradlew test            # full suite, real libvterm (Linux only)
./gradlew :app:run                               # launch against a live relay
./gradlew :app:createDistributable               # the jpackage image the release tars
```

Load-bearing details, each documented at its site:

- **Terminal** is libvterm through termlib's JNI bridge, cloned at a pinned
  commit and patched by `linux-terminal/patches/` (mouse dispatch, bracketed
  paste). The patch tasks declare the files they edit as outputs; without that
  the Kotlin sync after them reports up-to-date on a stale `TerminalNative.kt`.
  `LinuxTerminalEmulator` is a ~400-line emulator, not a port of termlib's
  Android one; callbacks never call back into the native side (deadlock).
- **Mouse rule** (xterm's): the program gets the pointer while `mouseMode != 0`
  unless Shift is held; otherwise clicks select, middle-click pastes PRIMARY,
  and the wheel scrolls the local scrollback. The alternate screen has no
  scrollback, so an agent transcript scrolls by wheel report only.
- **Accelerators are Ctrl+Shift / Ctrl+Alt only** — a bare Ctrl chord is
  terminal input. Dispatched at the `Window` (`onPreviewKeyEvent`) so they work
  with the sidebar focused.
- **Android-only APIs in shared `feature-workspace` sources** go in their own
  file, with a same-name no-op under `CodeRelayLinux/feature-workspace/src/main/kotlin`
  and an entry in the exclusion set in that module's `build.gradle.kts`
  (`BackGestureExclusion.kt`, `Haptics.kt`, `QrShareSheet.kt`). Only Android CI
  compiles the excluded files.
- **Everything the shared `WorkspaceScreen` cannot pass to the terminal host
  arrives ambiently**: `LocalTerminalTheme` (palette) and `LocalTerminalHooks`
  (clipboard, title, paste, zoom, scrollback size), provided once by `Main.kt`.
- **No push provider** (AD-4): notifications come from the coordinator's
  `agentStates` stream via `notify-send`, off the AWT thread, with
  click-to-focus through `--action`.
- **One instance per user session**: `SingleInstance` binds a Unix socket in
  `$XDG_RUNTIME_DIR`; a second launch forwards argv and exits.
- **Secrets** go to the Secret Service via `secret-tool` on stdin; there is no
  plaintext fallback by design.

## MCP Tools: code-review-graph

This project has a code-review-graph knowledge graph, kept current by a PostToolUse hook.
Use it for structural questions (callers and callees, the impact radius of a change, which
tests cover a symbol, architecture, review context for a diff), where it also sees
dependents reached through re-exports that text search misses. Use Grep/Read for text,
string literals, config keys and file contents.

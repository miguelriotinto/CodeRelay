<p align="center">
  <img src="docs/images/icon.png" width="128" height="128" alt="Code[Relay] app icon">
</p>

<h1 align="center">Code[Relay]</h1>

<p align="center">
  <strong>Your coding agents, on every screen you own.</strong><br>
  Run Claude Code, Codex and friends in real terminals on your Mac or Linux machine —<br>
  then pick them up from your iPhone, iPad, Android phone or another computer.
</p>

<p align="center">
  <a href="https://github.com/miguelriotinto/CodeRelay/releases/latest"><img alt="Latest release" src="https://img.shields.io/github/v/release/miguelriotinto/CodeRelay?label=release&color=ff5a1f"></a>
  <a href="https://github.com/miguelriotinto/coderelay-app/releases/latest"><img alt="Mac app" src="https://img.shields.io/github/v/release/miguelriotinto/coderelay-app?label=mac%20app&color=111111"></a>
  <img alt="Platforms" src="https://img.shields.io/badge/clients-iOS%20%C2%B7%20iPadOS%20%C2%B7%20macOS%20%C2%B7%20Android%20%C2%B7%20Linux-333333">
  <img alt="Server" src="https://img.shields.io/badge/server-macOS%20%C2%B7%20Linux-333333">
  <a href="LICENSE"><img alt="MIT license" src="https://img.shields.io/badge/license-MIT-333333"></a>
</p>

<p align="center">
  <img src="docs/images/hero.png" alt="Code[Relay] on a Mac, an Android phone and an iPhone, each attached to a Claude Code session on the same relay" width="100%">
</p>

---

Start a long agent run at your desk, walk away, and keep steering it from your
phone. Code[Relay] is a small server that keeps your terminal sessions alive on
the machine that does the work, and native apps that attach to them from
anywhere. Nothing runs in someone else's cloud: the relay is yours, your code
never leaves your machines, and a dropped connection only means reattaching to
exactly where you were.

## Why you'll like it

- **Sessions that outlive the connection.** Every session is a real login shell
  on your machine, kept running by the relay. Close the laptop, lose signal on
  the train, switch from phone to iPad — reattach and the full scrollback is
  replayed in one frame, as if you never left.
- **Made for coding agents.** Code[Relay] recognises Claude Code, Codex,
  opencode, Copilot CLI, Cursor Agent and Droid, and shows at a glance which
  sessions are **working** and which are **waiting for you**. Turn on push
  notifications and your phone tells you the moment an agent finishes or needs
  an answer.
- **One sidebar, every machine.** Pair up to eight relays — the studio Mac, the
  Linux build box, the laptop — and their sessions sit side by side, grouped by
  server and by git repository, with a badge for whatever needs attention.
- **Pairing in seconds.** `claude-relay setup` prints a QR code; scan it with
  the app and you are in. The code is single-use and expires in five minutes;
  each device gets its own token that you can revoke on its own.
- **A terminal that feels native everywhere.** SwiftTerm on Apple platforms,
  libvterm on Android and Linux: 256-colour and true-colour output, mouse
  reporting, a key bar with Esc/Tab/Ctrl/arrows on touch screens, swipe to
  scroll an agent's transcript, adjustable font size, and clickable links that
  only ever open `http`, `https` and `mailto`.
- **Clipboard in both directions.** Paste an image from your phone straight
  into the session; anything a program copies with OSC 52 (tmux, vim, kitty,
  Claude Code) lands on your device's clipboard.
- **Yours, end to end.** Self-hosted, open source (MIT), TLS when you leave
  your LAN, hashed tokens, a localhost-only admin API, rate-limited auth.

## Screenshots

<table>
  <tr>
    <td align="center" width="33%"><img src="docs/images/iphone-sessions.png" alt="Sessions list on iPhone, grouped by server and repository"><br><sub><b>iPhone</b> — every session on every server, grouped by repository, with agent state</sub></td>
    <td align="center" width="33%"><img src="docs/images/iphone-claude.png" alt="Claude Code running in a Code[Relay] session on iPhone"><br><sub><b>iPhone</b> — Claude Code in a live session, with the touch key bar</sub></td>
    <td align="center" width="33%"><img src="docs/images/android-claude.png" alt="The same Claude Code session on Android"><br><sub><b>Android</b> — the same session, attached from a Pixel</sub></td>
  </tr>
  <tr>
    <td align="center" colspan="2"><img src="docs/images/ipad-claude.png" alt="Claude Code session on iPad"><br><sub><b>iPad</b> — a full-width terminal with the extended key bar</sub></td>
    <td align="center"><img src="docs/images/android-workspace.png" alt="Android session drawer"><br><sub><b>Android</b> — the session drawer: servers, repositories, sessions</sub><br><br><img src="docs/images/duo-claude.png" alt="Code[Relay] on iPhone Duo"><br><sub><b>iPhone Duo</b> — edge to edge on both displays</sub></td>
  </tr>
</table>

<p align="center">
  <img src="docs/images/mac-window.png" alt="Code[Relay] for Mac: sidebar with servers and sessions next to a Claude Code terminal" width="100%"><br>
  <sub><b>Mac</b> — a native window with a sidebar and tabs, plus a menu-bar extra that keeps every session one click away</sub>
</p>

## Get it

| You want to… | Get |
|---|---|
| **Host sessions on a Mac** | `brew install miguelriotinto/coderelay/coderelay` |
| **Host sessions on Linux** (Arch/Omarchy, any systemd host) | the `coderelay-server-bin` package or tarball from the [latest release](https://github.com/miguelriotinto/CodeRelay/releases/latest) |
| **Use them from an iPhone or iPad** | Code[Relay] for iOS — the App Store release is in review |
| **Use them from a Mac** | [`CodeRelay-<version>.dmg`](https://github.com/miguelriotinto/coderelay-app/releases/latest), signed and notarized (Mac App Store release in review) |
| **Use them from Android** | `coderelay-vX.Y.Z-android.apk` from the [latest release](https://github.com/miguelriotinto/CodeRelay/releases/latest) |
| **Use them from a Linux desktop** | the `coderelay-bin` package or tarball from the [latest release](https://github.com/miguelriotinto/CodeRelay/releases/latest) |

## Up and running in a minute

```bash
# 1. On the machine that runs your agents
brew install miguelriotinto/coderelay/coderelay
claude-relay setup                 # starts the relay and prints a pairing QR

# 2. Optional: let Claude Code report its own state (working / waiting)
claude-relay hook install
```

**3.** Open Code[Relay] on your phone, tap **Pair**, scan the QR — and start a
session. Run `claude` in it, put the phone in your pocket, and come back to it
from any other device.

> Off your home network? Turn on TLS (below) and connect with `wss://`, or reach
> the relay over Tailscale / a VPN with a certificate. On a LAN, plain `ws://`
> just works.

## How it works

```mermaid
flowchart LR
  subgraph host["Your Mac or Linux machine"]
    direction TB
    pty1["zsh · claude"]
    pty2["zsh · swift test"]
    pty3["zsh · vim"]
    relay["claude-relay-server<br/>sessions · scrollback · agent state"]
    pty1 --- relay
    pty2 --- relay
    pty3 --- relay
  end
  relay <-- "WebSocket (TLS optional)<br/>token per device" --> iphone["iPhone / iPad"]
  relay <--> mac["Mac"]
  relay <--> android["Android"]
  relay <--> linux["Linux desktop"]
  relay -. "push: finished / needs input" .-> apns["APNs · FCM"]
```

The relay (`claude-relay-server`, Swift + SwiftNIO) owns the PTYs. Each session
keeps a scrollback ring buffer, so any client can attach, detach and reattach;
on attach the server resizes the PTY to the client's grid, replays the buffer,
then streams live output. It answers terminal queries itself (so no reply ever
arrives a network round-trip late as stray typed text), watches each session's
output to tell a working agent from a waiting one, and — if you enable it —
sends a coalesced push per repository when an agent finishes or needs you.
`claude-relay` is the CLI for setup, tokens, sessions, config and logs, talking
to a localhost-only admin API.

The clients share as much as they can: the iOS and Mac apps share one Swift
client library and UI atoms; the Android and Linux apps compile the same Kotlin
sources. Protocol rules that must agree — link safety, pairing URLs — are
tested against one shared set of JSON vectors in both languages.

---

# Reference

## Architecture

The macOS server/CLI and the two Apple clients are built from one Swift package; the Android client is a separate Gradle project under `CodeRelayAndroid/`.

**Swift package (server, CLI, shared libraries, Apple clients):**

- **CodeRelayServer** - WebSocket server (port 9200) and Admin HTTP API (port 9100)
- **CodeRelayCLI** - Command-line interface for managing tokens, sessions, and service
- **CodeRelayKit** - Shared library with protocol definitions, utilities, and `CodingAgent` registry
- **CodeRelayClient** - Swift client library for building custom clients (includes shared `SessionCoordinating` protocol and `SessionNaming` helpers)
- **CodeRelayApp** - iOS application with terminal emulation
- **CodeRelayMac** - Native macOS application with menu-bar persistence and full feature parity with iOS (both apps ship as **Code[Relay]**)

**Android client (separate Gradle project, `CodeRelayAndroid/`):**

- A native Jetpack Compose app that re-implements the client stack in Kotlin (protocol, WebSocket transport via OkHttp, session coordinator + recovery, and a real VT100 terminal via ConnectBot `termlib`). It speaks the identical wire protocol to the same server. The release-signed APK is published with every [release](https://github.com/miguelriotinto/CodeRelay/releases) (`vX.Y.Z` tags, under its own **Android client** section) next to the Linux client and server — see [`CodeRelayAndroid/RELEASE.md`](CodeRelayAndroid/RELEASE.md).

## Installation

### Homebrew (macOS)

```bash
brew install miguelriotinto/coderelay/coderelay
```

### Arch Linux / Omarchy

The server and CLI also run natively on Linux under a **systemd user service**.
Install the prebuilt package (statically linked; depends only on `curl`, with
`wl-clipboard`/`xclip` optional for image paste):

```bash
# the package is attached to every release
sudo pacman -U https://github.com/miguelriotinto/CodeRelay/releases/download/vX.Y.Z/coderelay-server-bin-X.Y.Z-1-x86_64.pkg.tar.zst
claude-relay setup                 # starts the service, prints a pairing QR
```

Every [release](https://github.com/miguelriotinto/CodeRelay/releases) has a
**Linux server + CLI** section (the `coderelay-server-bin` package, or
`claude-relay-vX.Y.Z-linux-x86_64.tar.gz` for other distros), a **Linux client**
section (the Compose Desktop app: `coderelay-bin-X.Y.Z-1-x86_64.pkg.tar.zst`, or
`coderelay-vX.Y.Z-linux-x86_64.tar.gz`), and an **Android client** section with
the APK. Upgrade by running the same `pacman -U` with the next release's URL.

`setup` installs and starts `claude-relay.service` for your user and prints the
pairing QR. The service runs while you are logged in; for a headless host that
must serve with nobody logged in, run `loginctl enable-linger`. Manage it with
the same commands as macOS — `claude-relay status | start | stop | restart |
logs show` — and read the service log with
`journalctl --user -u claude-relay -f`.

See [`docs/linux-server-spec.md`](docs/linux-server-spec.md) for the full design.

### From Source

**macOS** requires Xcode 15.0+ and macOS 14+:

```bash
git clone https://github.com/miguelriotinto/CodeRelay.git
cd CodeRelay
swift build -c release
```

**Linux** requires a Swift 6 toolchain and `cmake` (for the PTY C shim). The
Apple client libraries are excluded from the Linux build automatically:

```bash
swift build -c release --static-swift-stdlib --product claude-relay-server -Xlinker -lcurl
swift build -c release --static-swift-stdlib --product claude-relay -Xlinker -lcurl
```

Binaries will be in `.build/release/`:
- `claude-relay` - CLI tool
- `claude-relay-server` - Server daemon

## Setup in detail

### 1. Install and pair

```bash
brew install miguelriotinto/coderelay/coderelay
claude-relay setup
```

`setup` starts the service (using whichever manager owns it — Homebrew or a
launchd agent), then prints a QR code.

The QR carries a **single-use pairing code** that expires in five minutes, not
your auth token. The app exchanges it over the WebSocket for its own per-device
token, which shows up in `claude-relay token list` under the device's name and
can be revoked individually.

Scan it from the app's server list: iOS and Android open a camera scanner. On
macOS, use the **Pair** button in the server list and type the host and code by
hand (port defaults to 9200) — the Mac's `Cmd+Shift+Q` scanner reads
session-attach QRs only, not pairing QRs. A `coderelay://pair?…` deep link
does fill in every field.

> **Prefer to connect manually?** Mint a token instead and paste it into the
> app's Add Server sheet (labelled **Auth Token** on iOS, **Token** on macOS):
>
> ```bash
> claude-relay token create --label "my-device"
> ```

### 2. Optional: authoritative agent state

```bash
claude-relay hook install
```

Lets Claude Code report its lifecycle directly instead of the server inferring
state from the terminal screen. Safe to re-run; reverse with `hook uninstall`.

### 3. Check on it

```bash
claude-relay status     # includes which manager owns the service
claude-relay health
claude-relay logs show
```

> **Which service manager?** A Homebrew install is managed by `brew services`;
> `claude-relay load` installs its own launchd agent instead. Only ever use one
> — two managers would compete for the same port. The CLI detects which one owns
> your service and tells you the right command if you reach for the wrong one.

## CLI Commands

### Service Management
```bash
claude-relay setup         # Start service + generate pairing QR code
claude-relay hook install  # Install Claude Code state hook (optional)
claude-relay load          # Install and start launchd service
claude-relay unload        # Remove launchd service
claude-relay start         # Start the service
claude-relay stop          # Stop the service
claude-relay restart       # Restart the service
claude-relay status        # Check service status
claude-relay health        # Health check
```

### Token Management
```bash
claude-relay token create --label "device-name"     # Create new token
claude-relay token list                              # List all tokens
claude-relay token delete <token-id>                 # Delete a token
claude-relay token rotate <token-id>                 # Rotate (regenerate) a token
claude-relay token rename <token-id> --label "new"   # Rename a token
claude-relay token inspect <token-id>                # Show token details
```

### Session Management
```bash
claude-relay session list                            # List active sessions
claude-relay session inspect <session-id>            # Show session details
claude-relay session terminate <session-id>          # Terminate a session
```

### Logs
```bash
claude-relay logs show                               # Show recent logs
claude-relay logs tail                               # Follow log output
```

### Configuration
```bash
claude-relay config show                             # Show current config
claude-relay config set wsPort 9200                  # Set WebSocket port
claude-relay config set adminPort 9100               # Set admin API port
claude-relay config set bindAll false                # Restrict to 127.0.0.1 (default is 0.0.0.0, all interfaces)
claude-relay config set maxSessionsPerToken 50       # Cap sessions per token (0 = unlimited)
claude-relay config set logLevel info                # trace/debug/info/warning/error
claude-relay config validate                         # Sanity-check the running server's config
```

`config set` validates keys and value ranges locally before forwarding to the admin API — unknown keys, out-of-range ports, and bad log levels are rejected immediately. `config validate` is a lighter, separate check: it reads the config back over the admin API (so the service must be running) and verifies that each port is an integer in the 1024–65535 range the admin API accepts (the same bound `config set` enforces), and that `wsPort` and `adminPort` differ. It checks ports only — a clean `validate` is not full semantic validation of the config.

## Configuration

Configuration is stored at `~/.claude-relay/config.json`:

```json
{
  "wsPort": 9200,
  "adminPort": 9100,
  "detachTimeout": 0,
  "scrollbackSize": 524288,
  "tlsCert": "~/.claude-relay/certs/cert.pem",
  "tlsKey": "~/.claude-relay/certs/key.pem",
  "logLevel": "info",
  "maxSessionsPerToken": 50,
  "bindAll": true,
  "pushEnabled": false
}
```

**Configuration Options:**
- `wsPort` - WebSocket server port (default: 9200)
- `adminPort` - Admin HTTP API port (default: 9100)
- `detachTimeout` - Session timeout in seconds, 0 = never expire (default: 0)
- `scrollbackSize` - Maximum server-side scrollback ring-buffer size in bytes per session (default: 524288)
- `tlsCert` - Path to TLS certificate file for WebSocket server (optional)
- `tlsKey` - Path to TLS private key file for WebSocket server (optional)
- `logLevel` - Logging verbosity: "trace", "debug", "info", "warning", "error" (default: "info")
- `maxSessionsPerToken` - Maximum active (non-terminal) sessions per token; 0 = unlimited (default: 50)
- `bindAll` - When `true` (default), the WebSocket server binds `0.0.0.0` — it accepts connections from any interface (loopback, LAN, VPN, bridges). Set to `false` to bind `127.0.0.1` only. Startup logs an explicit warning when `bindAll=true` without TLS, because tokens travel in plaintext on the bound network.

**Push notification options** (all off/unset by default):
- `pushEnabled` - Master switch for sending pushes (default: `false`). Device tokens are accepted and stored even while this is off, so enabling it later needs no client reconnect.
- `pushNotifyOnFinished` - Server-wide default for "notify when an agent finishes"; a per-device preference overrides it (default: `false`)
- `apnsKeyPath` / `apnsKeyId` / `apnsTeamId` / `apnsBundleId` - APNs auth-key credentials for iOS/macOS delivery. `apnsKeyPath` must point at a readable `.p8`.
- `apnsUseSandbox` - Target the APNs sandbox host, for development builds (default: `false`)
- `fcmServiceAccountPath` / `fcmProjectId` - Firebase service-account JSON path and project id for Android delivery

A corrupt `config.json` is tolerated: the server logs to stderr and falls back to `RelayConfig.default` so launchd-managed services stay up. App-side, `terminalScrollbackLines` (iOS + macOS Settings, default 5000, max 25000) controls the client's in-memory terminal history independent of the server's ring buffer.

### TLS Configuration

To enable TLS encryption for the WebSocket server (recommended for network access):

1. **Generate a self-signed certificate** (for development/testing):
   ```bash
   mkdir -p ~/.claude-relay/certs
   openssl req -x509 -newkey rsa:4096 \
     -keyout ~/.claude-relay/certs/key.pem \
     -out ~/.claude-relay/certs/cert.pem \
     -days 365 -nodes -subj "/CN=localhost"
   ```

2. **Update config to enable TLS**:
   ```bash
   claude-relay config set tlsCert "~/.claude-relay/certs/cert.pem"
   claude-relay config set tlsKey "~/.claude-relay/certs/key.pem"
   ```

3. **Restart the server**:
   ```bash
   claude-relay restart
   ```

4. **iOS App**: Enable "Use TLS" toggle in the server configuration and use `wss://` URL scheme.

**Production TLS:**
For production deployments, use a valid certificate from a trusted CA (Let's Encrypt, etc.) instead of a self-signed certificate. The iOS app will require proper certificate trust for `wss://` connections.

**Note:** TLS is only applied to the WebSocket server (port 9200). The Admin API (port 9100) remains localhost-only without TLS.

### When TLS is required

Both the iOS and macOS apps scope App Transport Security via `NSAllowsLocalNetworking`, which permits plaintext WebSocket (`ws://`) only to:

- Loopback (`127.0.0.1`, `::1`)
- `.local` mDNS hostnames
- RFC 1918 private IPv4 (`10.0.0.0/8`, `172.16.0.0/12`, `192.168.0.0/16`)
- Link-local IPv6 (`fe80::/10`)

Plaintext `ws://` to any other address — including **Tailscale CGNAT addresses (`100.64.0.0/10`)**, IPv6 ULA (`fc00::/7`), VPN overlays whose endpoints sit outside the ranges above, and public hostnames — is refused by iOS/macOS before the WebSocket handshake reaches the server. If you reach the server from a non-private network, you must configure TLS on the server (see the steps above) and use a `wss://` URL in the app.

This is an iOS/macOS platform constraint: the `NSAppTransportSecurity` plist entry does not support CIDR ranges, so we cannot transparently allow CGNAT or ULA plaintext. TLS is the supported path for any non-LAN deployment.

## Development

### Build

```bash
swift build
```

### Run Tests

```bash
swift test                                    # All SPM tests (4 test targets)
swift test --filter CodeRelayKitTests       # Specific suite
swift test --filter testTokenGeneration       # Specific test
```

The SPM suite covers the protocol layer (envelope + client/server messages +
activity/session state + token generation + connection quality), the server
actors (`SessionManager`, `TokenStore`, `PTYSession` via `MockPTYSession`,
`SessionActivityMonitor`, `RateLimiter`, `RingBuffer`, `LogStore`,
`AdminRoutes` endpoints, config validation), the client (auth coordinator,
saved connections, session naming, session ownership, terminal view model +
LRU cache, recovery controller, WebSocket integration round-trip), and the CLI
(output formatter, admin client). Tests that require UIKit/AppKit or the
Keychain live in the Xcode test bundles (`CodeRelayAppTests` on iOS) — build
the `CodeRelayApp` scheme and run tests in Xcode to exercise them.

Contributions that add a new public API or a new branch should come with a
test in the corresponding `Tests/<Module>Tests/` directory (or
`CodeRelayAppTests/` for app-target code). Follow the existing patterns —
most suites use the `ProtocolTestCase` (Kit) or `SessionManagerTestCase`
(Server) base classes.

### iOS & Mac Apps

Both apps are configured in the same `project.yml` and generated by XcodeGen. Open `CodeRelay.xcodeproj` in Xcode and select a scheme:

- `CodeRelayApp` — iOS app, build for iPhone/iPad simulator or device
- `CodeRelayMac` — macOS app, build for "My Mac"

After modifying `CodeRelayClient` or `CodeRelayKit` sources, rebuild the app in Xcode to pick up changes.

See `CodeRelayMac/README.md` for Mac-specific setup notes (keyboard shortcuts, menu bar behavior, entitlements).

**Note for contributors:**
- `project.yml` contains a hardcoded `DEVELOPMENT_TEAM` — update this to your own Apple Developer Team ID.
- Run `xcodegen generate` after modifying `project.yml` to regenerate the Xcode project.

### Project Structure

```
CodeRelay/
├── Sources/
│   ├── CPTYShim/               # C shim for forkpty PTY operations
│   ├── CodeRelayKit/         # Shared protocol models, CodingAgent registry, utilities
│   ├── CodeRelayServer/      # WebSocket + HTTP server (NIO-based)
│   ├── CodeRelayCLI/         # Command-line interface (ArgumentParser)
│   ├── CodeRelayClient/      # Swift client library (shared across apps)
│   │   ├── Protocols/          # SessionCoordinating protocol
│   │   ├── Helpers/            # SessionNaming, SavedConnectionStore, NetworkMonitor, DeviceIdentifier
│   │   ├── ViewModels/         # SharedSessionCoordinator, TerminalViewModel, ServerStatusChecker
│   │   └── Views/              # Shared UI atoms: ConnectionQualityDot, ActivityDot, AgentColorPalette
├── CodeRelayApp/             # iOS application (SwiftUI, XcodeGen-managed)
│   ├── Views/                  # SwiftUI views + components
│   ├── ViewModels/             # Observable view models
│   └── Models/                 # App settings, saved connections
├── CodeRelayMac/             # macOS application (SwiftUI, XcodeGen-managed)
│   ├── Views/                  # SwiftUI views + menu-bar dropdown
│   ├── ViewModels/             # Observable view models
│   ├── Models/                 # App settings, saved connections
│   └── Helpers/                # SleepWakeObserver, image paste, key capture, launch-at-login
├── CodeRelayAndroid/         # Android application (Jetpack Compose, Gradle — separate build)
│   ├── core-protocol/          # Kotlin wire-protocol models (ClientMessage/ServerMessage/MessageEnvelope)
│   ├── core-net/               # OkHttp WebSocket transport + SessionController
│   ├── core-session/           # SessionCoordinator, RecoveryController, NetworkObserver (pure-JVM)
│   ├── core-storage/           # Token / ownership / saved-connection stores
│   ├── terminal/               # VT100 terminal (ConnectBot termlib) + session view model
│   ├── feature-servers|workspace|settings/  # Compose UI features
│   └── app/                    # Nav graph, MainActivity, connection wiring
├── CodeRelayLinux/           # Linux desktop client (Compose Desktop; compiles the Android modules' sources)
├── Tests/
│   ├── CodeRelayKitTests/    # Protocol, CodingAgent, ActivityState, SessionState, TokenGenerator, ConnectionQuality, RelayConfig, MessageEnvelope
│   ├── CodeRelayServerTests/ # SessionManager, TokenStore, RateLimiter, RingBuffer, ConfigValidation, ActivityMonitor, AdminRoutesEndpoint
│   ├── CodeRelayCLITests/    # OutputFormatter, AdminClient
│   └── CodeRelayClientTests/ # Auth, Connection, SessionNaming, TerminalViewModel, LRU cache, RecoveryController
├── CodeRelayAppTests/        # iOS app unit tests (AppSettings, terminal swipe scroll)
├── Formula/
│   └── coderelay.rb            # Homebrew formula
├── docs/                       # Design specs and implementation plans
└── Package.swift
```

## Wire Protocol

All WebSocket messages use `MessageEnvelope` with JSON encoding:

```json
{
  "type": "message_type",
  "payload": { ... }
}
```

**Client Messages:**
- `pair_request` - Redeem a single-use pairing code for a per-device token (sent **pre-auth**)
- `auth_request` - Authenticate with token (includes optional `protocolVersion`)
- `session_create` - Create new session (optional `name`, `cols`, `rows`)
- `session_attach` - Attach to session (optional `cols`, `rows`)
- `session_resume` - Resume detached session with scrollback replay (optional `skipReplay`, `cols`, `rows`)
- `session_detach` - Detach from session
- `session_terminate` - Terminate a session
- `session_list` - List own sessions
- `session_list_all` - List sessions across all tokens (for cross-device attach)
- `session_rename` - Rename a session
- `refresh` - Ask the server to force a screen repaint (delivers SIGWINCH so the foreground app re-emits its screen)
- `resize` - Resize terminal
- `paste_image` - Paste image data (base64)
- `register_push_token` - Register/update this device's push token and per-device preferences
- `unregister_push_token` - Remove this device's push registration
- `ping` - Keep-alive ping

**Server Messages:**
- `pair_success` - Pairing code redeemed; carries the minted `token`, `tokenId`, `label`, and (v3) the relay's `serverId`/`serverName`
- `auth_success` / `auth_failure` - Authentication result (includes optional `protocolVersion`, `capabilities`, and (v3) `serverId`/`serverName`)
- `session_created` - Session creation result
- `session_attached` - Attachment confirmation
- `session_resumed` - Resume confirmation
- `session_detached` - Detach confirmation
- `session_terminated` - Session terminated notification
- `session_expired` - Session expired notification
- `session_state` - Session state change
- `session_activity` - Coding agent running/idle activity push
- `session_stolen` - Another device attached to your session
- `session_renamed` - Session name changed
- `replay_complete` - Server has finished sending scrollback for an attach/resume; client may stop buffering and render
- `session_list_result` - List of own sessions
- `session_list_all_result` - List of all sessions
- `resize_ack` - Terminal resize acknowledged
- `paste_image_result` - Image paste success/failure
- `clipboard_update` - Host clipboard write captured from the PTY via OSC 52 (active session only)
- `push_token_ack` - Push registration accepted/rejected
- `pong` - Keep-alive response
- `error` - Error message

**Note:** Terminal I/O (`input`/`output`) is sent as raw binary WebSocket frames, not through the `MessageEnvelope` JSON protocol.

## Admin API

The Admin HTTP API (default port 9100) binds to `127.0.0.1` only. No authentication beyond localhost binding.

| Method | Path | Description |
|--------|------|-------------|
| `GET` | `/health` | Health check (`{"status": "ok"}`) |
| `GET` | `/status` | Server PID, uptime, session count |
| `GET` | `/sessions` | List all active sessions |
| `GET` | `/sessions/{id}` | Get session details |
| `DELETE` | `/sessions/{id}` | Terminate a session |
| `POST` | `/tokens` | Create token (body: `{"label": "...", "expiryDays": N}`) |
| `GET` | `/tokens` | List all tokens (metadata only) |
| `GET` | `/tokens/{id}` | Get token details |
| `DELETE` | `/tokens/{id}` | Delete a token |
| `POST` | `/tokens/{id}/rotate` | Rotate (regenerate) a token |
| `PATCH` | `/tokens/{id}` | Update token label (body: `{"label": "..."}`) |
| `GET` | `/config` | Get current configuration |
| `PUT` | `/config/{key}` | Update config value (body: `{"value": ...}`) |
| `GET` | `/logs` | Get recent logs (query: `?lines=N`, max 2000) |
| `POST` | `/pair/create` | Mint a single-use pairing code (used by `claude-relay setup`) |
| `POST` | `/hook/state` | Report authoritative agent lifecycle state (body: `{"sessionId": "...", "state": "..."}`) |

All responses are JSON. Token creation returns `201 Created`; all other successes return `200 OK`.

## Security

- All WebSocket connections require token-based authentication
- Tokens are stored securely with SHA-256 hashing (never plaintext)
- Optional TLS encryption for WebSocket connections (NIO-SSL, TLS 1.2 minimum)
- Admin API binds to localhost only (`127.0.0.1`) with a 64 KB request body cap
- Session isolation prevents cross-session access; `maxSessionsPerToken` caps fork-bomb risk per token
- IP-based rate limiting on failed authentication attempts (LRU-capped tracking dictionary to bound memory under scanning traffic)
- Server-side config validation prevents invalid/dangerous values; CLI validates client-side before forwarding
- Configure firewall rules if exposing ports externally

### Folder Permissions

The service runs as a LaunchAgent in your user context with full access to your home directory and user folders. The launchd plist includes:

- **Working Directory**: Set to your home directory
- **Environment Variables**: HOME, USER, and PATH properly configured
- **User Context**: Runs under your user account with standard permissions

**For access to protected folders (Documents, Desktop, Downloads, etc.):**

If you need the service to access macOS protected folders, grant Full Disk Access:

1. Open **System Settings** → **Privacy & Security** → **Full Disk Access**
2. Click the **+** button
3. Navigate to the server binary location:
   - Homebrew: `/opt/homebrew/bin/claude-relay-server` (Apple Silicon) or `/usr/local/bin/claude-relay-server` (Intel)
   - From source: `.build/release/claude-relay-server`
4. Add the binary and toggle it on

Note: This is only required if the terminal sessions need to access protected system folders.

## Contributing

Contributions are welcome! Please feel free to submit a Pull Request.

### Development Guidelines

1. Follow existing code style
2. Add tests for new features — at minimum, cover boundary values, error
   paths, and any backward-compat decoding (see how `RelayConfigTests`
   pins defaults across missing-field JSON)
3. Update documentation (README, CHANGELOG, CLAUDE.md)
4. Run `swift test` before submitting (the full SPM suite must pass; the
   pre-existing Keychain-dependent `AuthManagerTests` and one timing
   `SessionActivityMonitor` test may fail in sandboxed environments —
   they're environmental, not regressions). Android changes: run
   `./gradlew test` from `CodeRelayAndroid/`.
5. Ensure `swiftlint` passes (see `.swiftlint.yml`)

## License

MIT License - see [LICENSE](LICENSE) for details.

## Links

- **GitHub**: https://github.com/miguelriotinto/CodeRelay
- **Homebrew Tap**: https://github.com/miguelriotinto/homebrew-coderelay
- **Issues**: https://github.com/miguelriotinto/CodeRelay/issues

---

<p align="center">
  <sub>Part of the Code[] family:
  <a href="https://github.com/miguelriotinto/codewhisper-app">Code[Whisper]</a> ·
  <a href="https://github.com/miguelriotinto/CodeRelay">Code[Relay]</a> ·
  <a href="https://github.com/miguelriotinto/homebrew-codeproxy">Code[Proxy]</a> ·
  <a href="https://github.com/miguelriotinto/codemark-app">Code[Mark]</a> ·
  <a href="https://github.com/miguelriotinto/codelock-app">Code[Lock]</a> ·
  <a href="https://github.com/miguelriotinto/codegrid-app">Code[Grid]</a> ·
  <a href="https://github.com/miguelriotinto/codedock-app">Code[Dock]</a></sub>
</p>

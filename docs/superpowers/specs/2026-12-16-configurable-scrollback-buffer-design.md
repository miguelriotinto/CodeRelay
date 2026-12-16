# Configurable per-session scrollback buffer size

## Intent

Today the server's per-session `RingBuffer` — the thing that lets a client
reattach and replay what it missed — is sized from one process-wide config
value (`RelayConfig.scrollbackSize`, default 512 KB), settable only via
`claude-relay config set` on the host itself, and only taking effect for
sessions created after the next restart. There is no way for a client (phone,
laptop, anything talking over the WebSocket protocol) to express a
preference, and no way to see or change it short of SSHing into the relay.

The user wants a setting in every client's app, a slider from 100 KB to
2 MB in 100 KB steps, that controls how big that buffer is — traded off
against the fact that a bigger buffer means more RAM held per session and a
longer "Loading session … KB" wait on reattach (the loading sheet's byte
counter is a direct, unmodified readout of this same buffer being replayed —
confirmed empirically against the live dev relay, which already had
`scrollbackSize` manually set to exactly 2,097,152 bytes).

## Goals

- A buffer-size preference, selectable in 100,000-byte steps from 100,000 to
  2,000,000 bytes, exposed in Settings on iOS, macOS, Android, and Linux.
- The value actually changes the server-side `RingBuffer` capacity for
  sessions that client creates.
- Old clients and old servers keep working unchanged against new ones and
  vice versa (purely additive wire protocol change, no version bump).

## Non-goals

- Changing an already-created session's buffer after the fact (the
  `RingBuffer` has no resize API and nothing else in the protocol resizes a
  live session's fixed properties after creation either — `cols`/`rows` are
  the one exception, via a dedicated `resize` message, and buffer capacity
  doesn't have an analogous live-update story).
- Replacing or renaming the existing operator-facing `scrollbackSize` config
  key / `claude-relay config set scrollbackSize`. It remains the fallback
  default for any session whose creator doesn't send the new field (old
  clients, or a session created some other way).
- Fixing the pre-existing "config set doesn't take effect without a restart"
  gap for other config keys. Out of scope; noted only because it's why the
  per-session approach was chosen over a remote-editable global setting.
- Wiring up Android's currently-inert `terminalScrollbackLines` setting.
  Unrelated local-display setting, pre-existing gap, not touched here.

## Anti-goals

- A setting that silently fails to do anything (the Android scrollback-lines
  gap mentioned above is exactly the shape of bug to avoid repeating).
- A client able to request an unbounded buffer and blow up server memory —
  the range is enforced server-side regardless of what any particular
  client's UI offers.

**Accepted trade-off (confirmed with the user):** `scrollbackOverrideRange`'s
upper bound (2,000,000) is a fixed constant, not derived from the operator's
own `scrollbackSize`. On a relay where an operator has manually set
`scrollbackSize` above 2,000,000 (e.g. the dev relay this design was
validated against, which had it set to 2,097,152), a client that opts into
the new per-session override and drags it to its max gets a *smaller* buffer
than it would by leaving the setting untouched. This is intentional: the new
control only ever lets a session ask for less than or up to 2 MB — it never
raises the ceiling past whatever the operator's global default already
allows. Such an operator keeps benefiting from their higher default
automatically, by simply not sending an override.

## Constraints

- `RingBuffer.capacity` is `let`, sized once in `init`, no resize method
  (`Sources/CodeRelayServer/Services/RingBuffer.swift:11,17-23`).
- `SessionManager.createSession` reads `config.scrollbackSize` once per
  session (`Sources/CodeRelayServer/Actors/SessionManager.swift:111`) — the
  only existing hook point for a per-session override.
- The existing `cols`/`rows` spawn-grid pattern is the direct precedent:
  optional in `ClientMessage.sessionCreate`, resolved server-side with a
  default, echoed back in `ServerMessage.sessionCreated`, and persisted in
  `SessionInfo` (`Sources/CodeRelayServer/Network/SessionRequestHandlers.swift:87-126`,
  documented in `Sources/CodeRelayServer/CLAUDE.md` under "Attach grid").
- No WebSocket message today reads or writes server config; the Admin HTTP
  API is localhost-only. Confirmed no live-reload path exists for config
  changes — `SessionManager.config` is an immutable snapshot taken once at
  process start.

## Approaches considered

- **A — per-session, sent with `session_create`** (chosen). Mirrors the
  `cols`/`rows` pattern exactly. Scoped blast radius (one session), no new
  permission model, no live-reload problem, each device can have its own
  preference.
- **B — one relay-wide value, remotely editable.** Would need a new general
  config-mutation WS message (no precedent beyond push-token registration,
  which is device-scoped, not server-scoped) and would need the live-reload
  gap fixed first, since changing it would be pointless if it still required
  an operator to restart the process. Also raises a "should any device on a
  shared token be able to change this for everyone" question. Rejected per
  user's explicit choice of A.

## Decided design

### Wire protocol (`Sources/CodeRelayKit/Protocol/`)

`ClientMessage.sessionCreate` gains one new optional field, following the
exact shape `cols`/`rows` already use:

```swift
case sessionCreate(name: String? = nil, cols: UInt16? = nil, rows: UInt16? = nil,
                    scrollbackBytes: Int? = nil)
```

Encode/decode: `encodeIfPresent`/`decodeIfPresent` under a new
`PayloadCodingKeys.scrollbackBytes` case, same as `cols`. Omitted when nil —
old clients send nothing and get the server's existing default; new clients
talking to an old server send the field and it's silently ignored (unknown
JSON keys are dropped, same as every other additive field in this protocol).

`ServerMessage.sessionCreated` gains the *effective* value, as an **optional**
field (not mandatory like `cols`/`rows`, because an old server will never
send it and a new client must not choke decoding that message):

```swift
case sessionCreated(sessionId: UUID, cols: UInt16, rows: UInt16,
                     scrollbackBytes: Int? = nil)
```

`SessionInfo` (`Sources/CodeRelayKit/Models/SessionInfo.swift`) gains the same
optional field, following exactly how `agent`/`agentState`/`title`/
`workingDir` were added after the type's original fields — `Int? = nil`,
threaded through every `with(...)`/`transitioning(to:)` copy helper so it
isn't dropped on the next state transition. This surfaces the *effective*
buffer size for any session in `session_list`/`session_list_all`, not just
the one a client just created.

### Server (`Sources/CodeRelayServer/`)

- `RelayConfig` (`Sources/CodeRelayKit/Models/RelayConfig.swift`) gains a new
  shared bound, named and documented the same way `portRange` already is:

  ```swift
  /// Range a client may request via `session_create`'s `scrollbackBytes`.
  /// Decimal, not binary (100,000-byte steps divide evenly into this range;
  /// the pre-existing `scrollbackSize` operator default stays binary-valued
  /// and unclamped — this range only bounds the new per-session override).
  public static let scrollbackOverrideRange = 100_000...2_000_000
  ```

- `SessionManager.createSession` gains a `scrollbackBytes: Int? = nil`
  parameter. When present, clamp into `RelayConfig.scrollbackOverrideRange`
  (never reject the session — a value outside the range is clamped to the
  nearest bound, same philosophy as everywhere else a bad client input gets a
  safe fallback rather than a failure); when nil, use `config.scrollbackSize`
  exactly as today. The resolved value is what's passed to `ptyFactory` in
  place of the current bare `config.scrollbackSize`, and is stored on the
  returned `SessionInfo`.
- `handleSessionCreate` (`Sources/CodeRelayServer/Network/SessionRequestHandlers.swift:87`)
  takes the new field off `ClientMessage.sessionCreate` and threads it through
  to `createSession`, and includes it in the `sessionCreated` reply — same
  shape as how `grid` is threaded through today.
- This is a new, narrower bound alongside the existing bare-literal `1024`
  floor in `AdminRoutes.validateScrollbackSize`
  (`Sources/CodeRelayServer/Network/AdminRoutes.swift:492-495`) and
  `ConfigCommands.swift:83-84`. Leave those as-is — they validate the
  operator-facing global default, a separate, intentionally more permissive
  axis from the new per-session client override.
- Document the new bound in the top-level `CLAUDE.md` "Memory Bounds" list
  (worst case per session is unchanged at 2 MB — a client could already get
  that by whatever the operator's global default was; this feature makes it
  opt-in per session instead of mandatory for every session on the relay).

### Clients

Each client sends its stored preference (bytes) when it calls
`createSession`/`sessionCreate`, and stores it the same way
`terminalScrollbackLines` is stored today (so it persists across launches,
is per-device, and needs no server round-trip to read).

- **Swift (`SessionController.createSession`,
  `Sources/CodeRelayClient/SessionController.swift:271`)**: add a
  `scrollbackBytes: Int? = nil` parameter, threaded into
  `.sessionCreate(name:cols:rows:scrollbackBytes:)`. iOS/macOS
  `AppSettings` each get a new `@AppStorage` key (default 500,000 — the
  closest 100,000-step notch to the server's existing 512 KB default, so
  upgraders see no behavior change until they touch the new slider), read at
  the same call site `terminalScrollbackLines` already informs (iOS
  `Views/SettingsView.swift:41-46` / macOS `Views/SettingsView.swift:118-139`
  are the sibling settings to add this next to — but see UI note below on
  not visually conflating the two).
- **Kotlin (Android/Linux)**: mirror in `core-session`'s session-creation
  call and each platform's `AppSettings` `StateFlow<Int>`, same pattern as
  `terminalScrollbackLines` in `CodeRelayAndroid/feature-settings` and
  `CodeRelayLinux/feature-settings`.
- **UI**: a `Slider` (SwiftUI `Slider(value:in:step:)` / Compose `Slider`
  with `steps`), not the 4-option `Picker`/dropdown the existing
  scrollback-*lines* setting uses — 20 positions is too many for a picker.
  Label it distinctly from "Terminal Scrollback" (e.g. "Reconnect Buffer" or
  "Session Replay Buffer" — exact wording is a call for whoever implements
  each platform's Settings screen, not load-bearing) so the two don't read as
  the same thing; show the live value in human units (e.g. "600 KB" / "2.0
  MB") above or beside the slider, same idiom as the existing font-size
  `Stepper`. A one-line caption notes it only affects sessions created after
  the change — existing sessions keep whatever buffer they were created
  with.

### Compatibility summary

| Client | Server | Behavior |
|---|---|---|
| old | new | field omitted → server's existing default, unchanged from today |
| new | old | field sent → old server ignores unknown key, spawns at its own default; new client never receives `scrollbackBytes` back, treats it as unknown/default |
| new | new | client's preference clamped into `100,000...2,000,000`, applied, echoed back |

## What's left to the builder

- Exact `AppSettings` key names and default-value placement per platform
  (pick something that reads naturally next to each platform's existing
  settings; not load-bearing).
- Exact Settings UI wording/placement within each platform's existing
  Settings screen.
- Whether to add a unit test asserting `scrollbackOverrideRange` clamping at
  both ends (recommended, mirrors existing `AttachGridTests`-style coverage
  for the grid pattern) and a round-trip protocol test for the new field
  (also recommended, mirrors existing `ClientMessage`/`ServerMessage` codec
  tests).

# Configurable Scrollback Buffer Size Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Let a client request a per-session scrollback `RingBuffer` size (100,000–2,000,000 bytes, decimal) at session creation, settable from a Settings slider on every client (iOS, macOS, Android, Linux), fully backward compatible.

**Architecture:** One new optional field (`scrollbackBytes`) threaded through `ClientMessage.sessionCreate` → `SessionManager.createSession` → the PTY's `RingBuffer` → echoed back in `ServerMessage.sessionCreated` and stored on `SessionInfo`. No protocol version bump — same additive-optional-field pattern already used for `cols`/`rows`. Each client stores its own preference locally (same mechanism as the existing `terminalScrollbackLines` setting) and sends it on every `session_create` it issues.

**Tech Stack:** Swift (CodeRelayKit, CodeRelayServer, CodeRelayClient, iOS/macOS SwiftUI), Kotlin (core-protocol, core-net, Android/Linux Compose, shared between the two via source-dir sharing).

**Spec:** `docs/superpowers/specs/2026-12-16-configurable-scrollback-buffer-design.md`

## Global Constraints

- Wire field name: `scrollbackBytes` (optional `Int`/`Int?` depending on language), decimal-byte units.
- Valid range: `100_000...2_000_000` inclusive, named `RelayConfig.scrollbackOverrideRange` in Swift. This is a **fixed** constant — it does not widen even if the operator's own `scrollbackSize` default exceeds it (confirmed design decision).
- Out-of-range values are **clamped**, never rejected: `min(max(value, 100_000), 2_000_000)`.
- Omitted (`nil`) means "use the server's existing `config.scrollbackSize` default" — exactly today's behavior, unclamped.
- No protocol version bump. Both new fields (`ClientMessage.sessionCreate.scrollbackBytes`, `ServerMessage.sessionCreated.scrollbackBytes`) are optional on the wire in both directions.
- The existing `scrollbackSize` admin config key, its CLI/`AdminRoutes` validation (`>= 1024`, no ceiling), and `RingBuffer`'s fixed-capacity-at-init design are all untouched.
- New-install client default preference: 500,000 bytes (closest 100,000-step notch to the server's existing 524,288-byte default).
- Local preference key name across all four clients: `terminalBufferSize` (bytes), stored the same way each platform already stores `terminalScrollbackLines`.

## Review Focus

- A client sends `scrollbackBytes: 0` or a negative number (corrupted/hostile client) — must clamp to 100,000, never reach `RingBuffer.init`'s `precondition(capacity > 0)`, which would crash the server process.
- A client sends a value above 2,000,000 (hostile client, or a future UI bug) — must clamp to 2,000,000, not allocate an unbounded buffer.
- An old client (no `scrollbackBytes` field) talking to a new server — session creation must behave byte-for-byte as it does today (falls back to `config.scrollbackSize`, unclamped).
- A new client talking to an old server that never echoes `scrollbackBytes` back in `sessionCreated` — decoding the ack must not throw; the client must treat the missing value as unknown, not crash or hang a waiter.
- `SessionInfo` for a session created before this feature shipped (or by an old-client path) decodes with `scrollbackBytes` absent from JSON — must decode to `nil`, not throw, matching how `workingDir`/`agentState` already handle this.

---

### Task 1: Wire protocol — `CodeRelayKit`

**Files:**
- Modify: `Sources/CodeRelayKit/Protocol/ClientMessage.swift`
- Modify: `Sources/CodeRelayKit/Protocol/ServerMessage.swift`
- Modify: `Sources/CodeRelayKit/Models/SessionInfo.swift`
- Modify: `Sources/CodeRelayKit/Models/RelayConfig.swift`
- Create: `Tests/CodeRelayKitTests/ClientMessageScrollbackBytesTests.swift`
- Modify: `Tests/CodeRelayKitTests/ServerMessageTests.swift`
- Modify: `Tests/CodeRelayKitTests/SessionInfoTests.swift`

**Interfaces:**
- Produces: `ClientMessage.sessionCreate(name:cols:rows:scrollbackBytes:)` — new trailing `scrollbackBytes: Int? = nil`.
- Produces: `ServerMessage.sessionCreated(sessionId:cols:rows:scrollbackBytes:)` — new trailing `scrollbackBytes: Int? = nil`.
- Produces: `SessionInfo.scrollbackBytes: Int?` stored property (default `nil`), threaded through `transitioning(to:)`, `with(name:)`, `with(tokenId:)`, `enriched(...)`, and any other copy helper in the file that reconstructs a full `SessionInfo`.
- Produces: `RelayConfig.scrollbackOverrideRange: ClosedRange<Int>` static constant = `100_000...2_000_000`.

- [ ] **Step 1: Write the failing protocol tests**

In new `Tests/CodeRelayKitTests/ClientMessageScrollbackBytesTests.swift` (mirror the structure of `ClientMessageSessionCreateTests.swift` exactly — same `ProtocolTestCase` base, same round-trip idiom):

```swift
func testSessionCreateRoundTripsWithScrollbackBytes() throws {
    let original = ClientMessage.sessionCreate(name: "dev", scrollbackBytes: 1_500_000)
    // encode via MessageEnvelope.client(original), decode back, assert
    // case .client(.sessionCreate(_, _, _, let scrollbackBytes)) matches, == 1_500_000
}

func testSessionCreateRoundTripsWithoutScrollbackBytes() throws {
    // ClientMessage.sessionCreate(name: "dev") — assert decoded scrollbackBytes is nil
}

func testLegacySessionCreateJSONWithoutScrollbackBytesDecodes() throws {
    // same legacy-JSON idiom as testLegacySessionCreateJSONWithoutSizeDecodes:
    // {"type":"session_create","payload":{"name":"legacy"}} decodes with scrollbackBytes == nil
}
```

In `Tests/CodeRelayKitTests/ServerMessageTests.swift`, add (matching whatever round-trip helper the existing `sessionCreated` tests there already use):

```swift
func testSessionCreatedRoundTripsWithScrollbackBytes() throws {
    // ServerMessage.sessionCreated(sessionId: UUID(), cols: 80, rows: 24, scrollbackBytes: 2_000_000)
    // round-trip, assert scrollbackBytes == 2_000_000
}

func testSessionCreatedRoundTripsWithoutScrollbackBytes() throws {
    // ServerMessage.sessionCreated(sessionId: UUID(), cols: 80, rows: 24) — assert decoded nil
}

func testLegacySessionCreatedJSONWithoutScrollbackBytesDecodes() throws {
    // {"type":"session_created","payload":{"sessionId":"<uuid>","cols":80,"rows":24}}
    // decodes with scrollbackBytes == nil — proves a new client survives an old server's ack
}
```

In `Tests/CodeRelayKitTests/SessionInfoTests.swift`, add (following `testWorkingDirDefaultsNilAndAbsentKeyDecodesNil` exactly):

```swift
func testScrollbackBytesDefaultsNilAndAbsentKeyDecodesNil() throws {
    XCTAssertNil(base().scrollbackBytes)
    let json = #"{"id":"\#(UUID().uuidString)","state":"active-attached","tokenId":"t","createdAt":1,"cols":80,"rows":24}"#
    let decoded = try JSONDecoder().decode(SessionInfo.self, from: Data(json.utf8))
    XCTAssertNil(decoded.scrollbackBytes)
}

func testScrollbackBytesRoundTripsAndSurvivesCopyHelpers() throws {
    let info = SessionInfo(id: UUID(), name: "s", state: .activeAttached, tokenId: "t",
                           createdAt: Date(), cols: 80, rows: 24, scrollbackBytes: 750_000)
    let back = try JSONDecoder().decode(SessionInfo.self, from: JSONEncoder().encode(info))
    XCTAssertEqual(back.scrollbackBytes, 750_000)
    XCTAssertEqual(info.transitioning(to: .activeDetached).scrollbackBytes, 750_000)
    XCTAssertEqual(info.with(name: "renamed").scrollbackBytes, 750_000)
}
```

- [ ] **Step 2: Run the new tests to verify they fail to compile/fail**

Run: `swift test --filter CodeRelayKitTests`
Expected: FAIL (missing `scrollbackBytes` parameter/property everywhere referenced above).

- [ ] **Step 3: Add `RelayConfig.scrollbackOverrideRange`**

In `RelayConfig.swift`, next to the existing `portRange` doc comment and constant, add:

```swift
/// Range a client may request via `session_create`'s `scrollbackBytes`.
/// Fixed, not derived from `scrollbackSize` — see the design doc's
/// "Accepted trade-off" note. Decimal, not binary: 100,000-byte steps
/// divide evenly into this range.
public static let scrollbackOverrideRange = 100_000...2_000_000
```

- [ ] **Step 4: Add `scrollbackBytes` to `ClientMessage.sessionCreate`**

Update the case declaration, `encodePayload`, `decode(typeString:from:)` (`session_create` branch), and add `case scrollbackBytes` to `PayloadCodingKeys` — same `encodeIfPresent`/`decodeIfPresent` treatment already given to `cols`.

- [ ] **Step 5: Add `scrollbackBytes` to `ServerMessage.sessionCreated`**

Same treatment, on the `ServerMessage` side: case declaration, `encodePayload`, `decode(typeString:from:)` (`session_created` branch), `PayloadCodingKeys`. Note `PayloadCodingKeys` already has a `code`/`cols` style enum here too — reuse the key name `scrollbackBytes`, encoded/decoded with `encodeIfPresent`/`decodeIfPresent`.

- [ ] **Step 6: Add `scrollbackBytes` to `SessionInfo`**

Add `public let scrollbackBytes: Int?` as a stored property. `SessionInfo` has a
**hand-written custom memberwise `init` (not auto-synthesized)** — add
`scrollbackBytes: Int? = nil` as a new trailing parameter to that existing
`init(id:name:state:tokenId:createdAt:cols:rows:activity:agent:agentState:title:workingDir:)`
and assign `self.scrollbackBytes = scrollbackBytes` in its body (this is required
for Task 2 to be able to construct a `SessionInfo` with a non-nil value — there
is no other way to set the property). Then thread it through every copy helper
(`transitioning(to:)`, `with(name:)`, `with(tokenId:)`, `enriched(...)`, and any
other reconstructing helper later in the file) exactly as `workingDir` was
threaded through — read the whole file first since the earlier `Read` only
showed the first ~80 lines. `Codable` conformance needs no separate change:
`SessionInfo`'s `Codable` is auto-synthesized, and Swift's synthesis already
treats an `Optional` stored property as present-or-absent on decode (confirmed
by `workingDir`'s existing `testWorkingDirDefaultsNilAndAbsentKeyDecodesNil`).

- [ ] **Step 7: Run tests to verify they pass**

Run: `swift test --filter CodeRelayKitTests`
Expected: PASS

- [ ] **Step 8: Commit**

```bash
git add Sources/CodeRelayKit Tests/CodeRelayKitTests
git commit -m "feat(protocol): add optional scrollbackBytes to session_create/session_created"
```

---

### Task 2: Server — `CodeRelayServer`

**Files:**
- Modify: `Sources/CodeRelayServer/Actors/SessionManager.swift`
- Modify: `Sources/CodeRelayServer/Network/SessionRequestHandlers.swift`
- Modify: `Tests/CodeRelayServerTests/SessionManagerTestCase.swift` (shared `MockPTYSession`)
- Create: `Tests/CodeRelayServerTests/SessionScrollbackOverrideTests.swift`
- Modify: `CLAUDE.md` (top-level) — "Wire Protocol" and "Memory Bounds" sections

**Interfaces:**
- Consumes: `RelayConfig.scrollbackOverrideRange` (Task 1).
- Consumes: `ClientMessage.sessionCreate`'s new `scrollbackBytes` field, `ServerMessage.sessionCreated`'s new field (Task 1).
- Produces: `SessionManager.createSession(tokenId:cols:rows:name:scrollbackBytes:)` — new trailing `scrollbackBytes: Int? = nil` parameter; the returned `SessionInfo.scrollbackBytes` carries the *resolved* (clamped-or-defaulted) value.
- Produces: `handleSessionCreate(name:cols:rows:scrollbackBytes:context:)` — new parameter threaded from the wire message into `createSession` and back out into the `sessionCreated` reply.

- [ ] **Step 1: Write the failing SessionManager tests**

In new `Tests/CodeRelayServerTests/SessionScrollbackOverrideTests.swift`, using the same fixture-building style as `AttachGridTests.swift` (a `SessionManager` constructed with a `ptyFactory` closure that records what it was called with — extend `MockPTYSession` first, see Step 2):

```swift
func testCreateSessionClampsScrollbackBelowMinimum() async throws {
    // createSession(tokenId:, scrollbackBytes: 10) -> resulting SessionInfo.scrollbackBytes == 100_000
    // and the MockPTYSession the factory produced recorded spawnScrollbackSize == 100_000
}

func testCreateSessionClampsScrollbackAboveMaximum() async throws {
    // scrollbackBytes: 10_000_000 -> resolved to 2_000_000
}

func testCreateSessionClampsNegativeAndZeroScrollback() async throws {
    // scrollbackBytes: 0 and scrollbackBytes: -5 -> both resolve to 100_000
    // (this is the crash-risk case: RingBuffer.init has precondition(capacity > 0))
}

func testCreateSessionWithinRangeIsUsedAsIs() async throws {
    // scrollbackBytes: 750_000 -> resolved to 750_000 exactly
}

func testCreateSessionWithoutScrollbackBytesUsesConfigDefault() async throws {
    // scrollbackBytes: nil -> resolved to config.scrollbackSize, UNCLAMPED
    // (construct the SessionManager's RelayConfig with scrollbackSize set to
    // something outside 100_000...2_000_000, e.g. 50_000 or 3_000_000, and
    // assert the resolved value is exactly that config value, not clamped —
    // this is the "accepted trade-off" behavior, pin it explicitly)
}
```

- [ ] **Step 2: Extend `MockPTYSession` to record the scrollback size it was spawned with**

In `Tests/CodeRelayServerTests/SessionManagerTestCase.swift`, add a stored property (mirroring the existing `spawnGrid` comment/pattern) and capture it in `init`:

```swift
let spawnScrollbackSize: Int
// in init(sessionId:cols:rows:scrollbackSize:): self.spawnScrollbackSize = scrollbackSize
```

- [ ] **Step 3: Run the new tests to verify they fail**

Run: `swift test --filter SessionScrollbackOverrideTests`
Expected: FAIL (no `scrollbackBytes` parameter on `createSession` yet).

- [ ] **Step 4: Implement the clamp/default resolution and thread it through `SessionManager.createSession`**

Add the parameter `scrollbackBytes: Int? = nil` to `createSession`. Resolve it with:

```swift
let resolvedScrollback = scrollbackBytes.map {
    min(max($0, RelayConfig.scrollbackOverrideRange.lowerBound), RelayConfig.scrollbackOverrideRange.upperBound)
} ?? config.scrollbackSize
```

Pass `resolvedScrollback` to `ptyFactory` in place of the current bare `config.scrollbackSize` (`SessionManager.swift:111`), and pass it into the `SessionInfo(...)` constructed a few lines below as `scrollbackBytes: resolvedScrollback`.

- [ ] **Step 5: Thread the field through `handleSessionCreate`**

In `SessionRequestHandlers.swift:87`, add `scrollbackBytes: Int?` to the function signature, pass it into `mgr.createSession(...)`, and include the resolved value (read off the returned `SessionInfo`) in the `.sessionCreated(...)` reply at line 118. Update the one call site in `RelayMessageHandler` that decodes `ClientMessage.sessionCreate` and calls `handleSessionCreate` to pass the new field through.

- [ ] **Step 6: Run tests to verify they pass**

Run: `swift test --filter SessionScrollbackOverrideTests`
Expected: PASS

- [ ] **Step 7: Run the full server + kit suite to check for regressions**

Run: `swift test --filter CodeRelayServerTests && swift test --filter CodeRelayKitTests`
Expected: PASS (in particular `AttachGridTests` must still pass unchanged — this task touches the same call sites).

- [ ] **Step 8: Document the new bound and field in top-level `CLAUDE.md`**

Add one line to the "Memory Bounds" list: `RelayConfig.scrollbackOverrideRange` — 100,000–2,000,000 bytes, the range a client may request per-session via `session_create`'s `scrollbackBytes`, clamped not rejected. Add a short note to the "Wire Protocol" section's versioning paragraph alongside the existing `deviceId`/`capabilities` examples, naming `scrollbackBytes` as another additive optional field needing no version bump.

- [ ] **Step 9: Commit**

```bash
git add Sources/CodeRelayServer Tests/CodeRelayServerTests CLAUDE.md
git commit -m "feat(server): clamp and apply per-session scrollback buffer override"
```

---

### Task 3: Swift client wiring + iOS Settings

**Files:**
- Modify: `Sources/CodeRelayClient/SessionController.swift:271`
- Modify: `CodeRelayApp/Models/AppSettings.swift`
- Modify: `CodeRelayApp/Views/SettingsView.swift`
- Modify: `CodeRelayApp/Views/Components/RelayTerminalView.swift` (or wherever `createSession`/`createNewSession` is actually called — grep for the coordinator's call site; `SessionController.createSession` itself is the one to extend, its caller just needs the new argument threaded through if the coordinator doesn't already read the server's own default)
- Test: add to whatever existing `SessionControllerTests`/integration test already exercises `createSession` (follow existing naming)

**Interfaces:**
- Consumes: `ClientMessage.sessionCreate`/`ServerMessage.sessionCreated`'s new `scrollbackBytes` field (Task 1).
- Produces: `SessionController.createSession(name:cols:rows:scrollbackBytes:)` — new trailing `scrollbackBytes: Int? = nil`.
- Produces: `AppSettings.shared.terminalBufferSize: Int` (iOS), `@AppStorage("terminalBufferSize")`, default `500_000`.

- [ ] **Step 1: Write the failing test for `SessionController.createSession` sending the new field**

This task depends on both Task 1 (protocol) and Task 2 (server threading) —
both must already be merged, since this test exercises the real round trip
through a live server. Find the existing test (or integration fixture) that
already asserts `createSession`'s `cols`/`rows` reach the wire (likely in
`AttachGridTests.swift` or a `SessionControllerTests.swift`) and add a sibling
assertion that `scrollbackBytes` passed to `createSession` round-trips into the
`sessionCreated` response's `scrollbackBytes`. If no such test file exists yet,
create `Tests/CodeRelayClientTests/SessionControllerScrollbackBytesTests.swift`
using the same fixture style as `AttachGridTests.swift` (real server + real
client over a socket, `MockPTYSession`) rather than guessing at a nonexistent
file.

- [ ] **Step 2: Run it, confirm it fails**

Run: `swift test --filter <the test's suite name>`
Expected: FAIL (no such parameter yet).

- [ ] **Step 3: Add the parameter to `SessionController.createSession`**

```swift
public func createSession(name: String? = nil, cols: UInt16? = nil, rows: UInt16? = nil,
                          scrollbackBytes: Int? = nil) async throws -> UUID
```

Thread it into `.sessionCreate(name:cols:rows:scrollbackBytes:)` at the existing call site (`SessionController.swift:273`).

- [ ] **Step 4: Run it, confirm it passes**

Run: `swift test --filter <suite name>`
Expected: PASS

- [ ] **Step 5: Add the `terminalBufferSize` setting to iOS `AppSettings`**

In `CodeRelayApp/Models/AppSettings.swift`, next to the existing `terminalScrollbackLines` property (around line 31):

```swift
/// Per-session server-side scrollback RingBuffer size requested at session
/// creation, in bytes (100,000...2,000,000, 100,000-byte steps). Unrelated
/// to `terminalScrollbackLines` — that's local display history, this is
/// server-side reconnect replay.
@AppStorage("terminalBufferSize") var terminalBufferSize: Int = 500_000
```

- [ ] **Step 6: Thread the setting into session creation**

Find the call site(s) where the app calls `SessionController.createSession`/`SharedSessionCoordinator.createNewSession` (grep for `createSession(` in `CodeRelayApp`/`CodeRelayClient`'s coordinator) and pass `scrollbackBytes: AppSettings.shared.terminalBufferSize`.

- [ ] **Step 7: Add the Settings UI slider**

In `CodeRelayApp/Views/SettingsView.swift`, next to the existing "Terminal Scrollback" `Picker` (around line 41-46), add a distinctly labeled control (e.g. "Reconnect Buffer" — exact wording is the implementer's call per the design doc):

```swift
Slider(
    value: Binding(
        get: { Double(AppSettings.shared.terminalBufferSize) },
        set: { AppSettings.shared.terminalBufferSize = Int($0) }
    ),
    in: 100_000...2_000_000,
    step: 100_000
)
```

with a label above/beside it showing the current value in human units (values `< 1_000_000` as `"\(n / 1000) KB"`, else `"\(String(format: "%.1f", Double(n) / 1_000_000)) MB"`), and a caption noting it only affects sessions created after the change.

- [ ] **Step 8: Build and manually verify on iOS simulator**

Build the iOS app, open Settings, confirm the slider snaps to 100,000-byte steps between 100,000 and 2,000,000 and the label updates live.

- [ ] **Step 9: Commit**

```bash
git add Sources/CodeRelayClient CodeRelayApp
git commit -m "feat(ios): add configurable scrollback buffer size setting"
```

---

### Task 4: macOS Settings

**Files:**
- Modify: `CodeRelayMac/Models/AppSettings.swift`
- Modify: `CodeRelayMac/Views/SettingsView.swift`
- Modify: the macOS session-creation call site (mirrors Task 3 Step 6, on the macOS coordinator)

**Interfaces:**
- Consumes: `SessionController.createSession(...scrollbackBytes:)` (Task 3).

- [ ] **Step 1: Add `terminalBufferSize` to macOS `AppSettings`**

Same as Task 3 Step 5, namespaced like the existing `com.clauderelay.mac.terminalScrollbackLines` key (e.g. `com.clauderelay.mac.terminalBufferSize`), default `500_000`.

- [ ] **Step 2: Thread it into macOS session creation**

Same as Task 3 Step 6, on whichever macOS call site invokes `createSession`.

- [ ] **Step 3: Add the Settings UI slider**

In `CodeRelayMac/Views/SettingsView.swift`, next to the existing "Terminal Scrollback" `Picker`/`SettingsGroupRow` (around line 118-139), add the same `Slider` control inside a `SettingsGroupRow`, matching that file's existing custom design-system idiom rather than Task 3's bare SwiftUI layout.

- [ ] **Step 4: Build and manually verify on macOS**

Build the macOS app, open Settings, confirm the slider behaves the same as iOS's.

- [ ] **Step 5: Commit**

```bash
git add CodeRelayMac
git commit -m "feat(macos): add configurable scrollback buffer size setting"
```

---

### Task 5: Kotlin shared protocol/session wiring + Android Settings

**Files:**
- Modify: `CodeRelayAndroid/core-protocol/src/main/kotlin/relay/protocol/ClientMessage.kt`
- Modify: `CodeRelayAndroid/core-protocol/src/main/kotlin/relay/protocol/ServerMessage.kt`
- Modify: `CodeRelayAndroid/core-protocol/src/main/kotlin/relay/protocol/SessionInfo.kt`
- Modify: `CodeRelayAndroid/core-protocol/src/main/kotlin/relay/protocol/MessageEnvelope.kt`
- Modify: `CodeRelayAndroid/core-net/src/main/kotlin/relay/net/SessionController.kt:255`
- Modify: `CodeRelayAndroid/core-protocol/src/test/kotlin/relay/protocol/MessageEnvelopeTest.kt`
- Modify: `CodeRelayAndroid/feature-settings/.../AppSettings.kt`
- Modify: `CodeRelayAndroid/feature-settings/.../SettingsScreen.kt`

These `core-*` files are shared with Linux by source-dir inclusion (per top-level `CLAUDE.md`), so Task 6 needs no further protocol changes — only its own UI.

**Interfaces:**
- Produces: `ClientMessage.SessionCreate(name, cols, rows, scrollbackBytes: Int? = null)`.
- Produces: `ServerMessage.SessionCreated(sessionId, cols, rows, scrollbackBytes: Int? = null)`.
- Produces: `SessionInfo.scrollbackBytes: Int? = null`.
- Produces: whatever Kotlin `core-net` `SessionController`'s session-creation function signature becomes (mirror Task 3's Swift signature — add a trailing `scrollbackBytes: Int? = null` parameter).
- Produces: `AppSettings.terminalBufferSize: StateFlow<Int>`, default `500_000`.

- [ ] **Step 1: Write the failing `MessageEnvelopeTest` cases**

In `MessageEnvelopeTest.kt`, mirroring the existing `SessionCreate` round-trip tests at/around line 198-219:

```kotlin
@Test
fun sessionCreateEncodesScrollbackBytes() {
    // MessageEnvelope.encodeClient(ClientMessage.SessionCreate("dev", scrollbackBytes = 1_500_000))
    // assert the encoded JSON payload contains "scrollbackBytes":1500000
}

@Test
fun sessionCreatedDecodesScrollbackBytes() {
    // decode {"type":"session_created","payload":{"sessionId":"...","cols":80,"rows":24,"scrollbackBytes":2000000}}
    // assert ServerMessage.SessionCreated.scrollbackBytes == 2_000_000
}

@Test
fun sessionCreatedDecodesWithoutScrollbackBytes() {
    // decode without the key present -> scrollbackBytes == null
}
```

- [ ] **Step 2: Run, confirm they fail to compile**

Run: `cd CodeRelayAndroid && ./gradlew :core-protocol:test`
Expected: FAIL

- [ ] **Step 3: Add `scrollbackBytes` to `ClientMessage.SessionCreate` and its `MessageEnvelope` encoder**

```kotlin
data class SessionCreate(
    val name: String? = null,
    val cols: UShort? = null,
    val rows: UShort? = null,
    val scrollbackBytes: Int? = null,
) : ClientMessage
```

In the encoder block (`MessageEnvelope.kt`, the `is ClientMessage.SessionCreate ->` branch), add `message.scrollbackBytes?.let { put("scrollbackBytes", JsonPrimitive(it)) }`.

- [ ] **Step 4: Add `scrollbackBytes` to `ServerMessage.SessionCreated` and its decoder**

```kotlin
data class SessionCreated(
    val sessionId: UUID, val cols: UShort, val rows: UShort,
    val scrollbackBytes: Int? = null,
) : ServerMessage
```

In the `"session_created" ->` decode branch, add `payload.intOrNull("scrollbackBytes")` as the fourth constructor argument (the helper already exists in the file, per Task research).

- [ ] **Step 5: Add `scrollbackBytes` to `SessionInfo`**

```kotlin
val scrollbackBytes: Int? = null,
```

(kotlinx.serialization `@Serializable` data class — no manual codec to update, unlike `ClientMessage`/`ServerMessage`.)

- [ ] **Step 6: Run tests to verify they pass**

Run: `cd CodeRelayAndroid && ./gradlew :core-protocol:test`
Expected: PASS

- [ ] **Step 7: Thread the field through `core-net`'s `SessionController`**

At `SessionController.kt:255`, add a trailing `scrollbackBytes: Int? = null` parameter to whatever function wraps `ClientMessage.SessionCreate(name, cols, rows)` and pass it through as the fourth constructor argument.

- [ ] **Step 8: Add `terminalBufferSize` to Android `AppSettings`**

In `CodeRelayAndroid/feature-settings/.../AppSettings.kt`, next to `terminalScrollbackLines` (around line 159-160, 188), add a `StateFlow<Int>` named `terminalBufferSize`, default `500_000`, persisted the same way.

- [ ] **Step 9: Thread it into Android session creation**

Find where Android's `HubViewModel`/coordinator calls the `core-net` session-creation function and pass `scrollbackBytes = appSettings.terminalBufferSize.value`.

- [ ] **Step 10: Add the Settings UI control**

In `CodeRelayAndroid/feature-settings/.../SettingsScreen.kt`, next to the existing `ScrollbackPickerRow` (around line 239-267), add a Compose `Slider` (not a dropdown — 20 steps), `steps = 18` (19 gaps between 20 values, Compose's `steps` parameter counts intermediate marks), `valueRange = 100_000f..2_000_000f`, labeled distinctly from "Terminal Scrollback" per the design doc, formatted the same human-units way as Task 3 Step 7.

- [ ] **Step 11: Build and manually verify on the Android emulator**

Build, open Settings, confirm the slider snaps correctly.

- [ ] **Step 12: Commit**

```bash
git add CodeRelayAndroid
git commit -m "feat(android): add configurable scrollback buffer size setting"
```

---

### Task 6: Linux Settings

**Files:**
- Modify: `CodeRelayLinux/feature-settings/.../AppSettings.kt` (Linux's own settings store, separate from Android's)
- Modify: `CodeRelayLinux/app/src/main/kotlin/relay/app/Main.kt` (wiring, around lines 202, 458, 474 — mirrors where `terminalScrollbackLines` is threaded through `TerminalHooks`)
- Modify: whichever Linux Compose screen renders Settings (locate via the same pattern as `terminalScrollbackLines`'s consumption)

**Interfaces:**
- Consumes: `ClientMessage.SessionCreate(..., scrollbackBytes:)`, `core-net` `SessionController`'s new parameter (Task 5 — shared source, no Linux-side protocol changes needed).

- [ ] **Step 1: Add `terminalBufferSize` to Linux `AppSettings`**

Mirror Task 5 Step 8's shape (`StateFlow<Int>`, default `500_000`), in Linux's own `feature-settings` module.

- [ ] **Step 2: Thread it into Linux session creation**

In `Main.kt`, wherever the app calls the `core-net` session-creation function (same call Task 5 extended), pass the Linux `AppSettings`'s `terminalBufferSize` value.

- [ ] **Step 3: Add the Settings UI control**

Add the same Compose `Slider` as Task 5 Step 10, in Linux's Settings screen.

- [ ] **Step 4: Build and manually verify**

Run: `cd CodeRelayLinux && ./gradlew :app:run`
Confirm the new slider appears in Settings and behaves correctly against a live relay.

- [ ] **Step 5: Commit**

```bash
git add CodeRelayLinux
git commit -m "feat(linux): add configurable scrollback buffer size setting"
```

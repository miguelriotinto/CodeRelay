import Foundation
import CodeRelayKit
#if canImport(SystemConfiguration)
import SystemConfiguration
#endif

/// Mints and persists the relay's `ServerIdentity` (multi-server spec §6.1).
///
/// The id lives in `instance.json` next to `config.json` and `tokens.json`;
/// it is created on first start and reused forever after. The name is **not**
/// persisted: it is resolved at every startup from the `serverName` config key
/// (sanitised like a pairing label) or, when unset, the host name — so renaming
/// a machine renames the relay without touching its identity.
///
/// `load` never throws. Like `ConfigManager.load()`, a corrupt file is worse
/// to die on than to replace: the old id is lost (clients re-learn it on their
/// next handshake), an error is logged, and a fresh id is written in its place.
enum ServerIdentityStore {

    /// Only `id` is load-bearing. `createdAt` is written for operators and
    /// decoded leniently, so a hand-written `{"id":"…"}` or a differently
    /// formatted timestamp never reads as corruption and discards a good id.
    private struct Persisted: Codable {
        let id: UUID
        let createdAt: Date?
    }

    /// One source of truth for the location: `RelayConfig.instanceFile`.
    static let fileName = RelayConfig.instanceFile.lastPathComponent
    static let fallbackName = "CodeRelay"

    private static let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        e.outputFormatting = [.prettyPrinted, .sortedKeys]
        return e
    }()
    private static let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .custom { decoder in
            // Lenient: a string, a number or anything else all decode; the date
            // is informational and never used for a decision.
            let raw = try? decoder.singleValueContainer().decode(String.self)
            return raw.flatMap { ISO8601DateFormatter().date(from: $0) } ?? Date.distantPast
        }
        return d
    }()

    static func load(directory: URL = RelayConfig.configDirectory,
                     configuredName: String?,
                     hostName: String = defaultHostName()) -> ServerIdentity {
        let file = directory.appendingPathComponent(fileName)
        let name = resolveName(configured: configuredName, hostName: hostName)
        let fm = FileManager.default

        if fm.fileExists(atPath: file.path) {
            do {
                let persisted = try decoder.decode(Persisted.self, from: Data(contentsOf: file))
                return ServerIdentity(id: persisted.id, name: name)
            } catch {
                RelayLogger.log(.error, category: "server",
                    "instance.json at \(file.path) is unreadable (\(error)); minting a new server id")
            }
        }

        let minted = Persisted(id: UUID(), createdAt: Date())
        do {
            if !fm.fileExists(atPath: directory.path) {
                try fm.createDirectory(at: directory, withIntermediateDirectories: true)
            }
            try encoder.encode(minted).write(to: file, options: .atomic)
            try fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file.path)
            RelayLogger.log(category: "server", "Minted server id \(minted.id.uuidString)")
        } catch {
            // Still return a usable identity for this process; the next start
            // will try to persist again.
            RelayLogger.log(.error, category: "server",
                "Could not persist instance.json at \(file.path): \(error)")
        }
        return ServerIdentity(id: minted.id, name: name)
    }

    /// The machine's name for the default relay name: the computer name the
    /// user set (macOS), else the kernel host name, else Foundation's lookup.
    ///
    /// `ProcessInfo.hostName` is last on purpose. It resolves through the
    /// network, so a relay launchd started before the network had settled
    /// announced itself as `mac.localdomain` until its next restart. The first
    /// two are held by the machine itself and answer the same at any moment.
    static func defaultHostName(computerName: String? = systemComputerName(),
                                kernelHostName: String? = systemKernelHostName(),
                                lookup: () -> String = { ProcessInfo.processInfo.hostName }) -> String {
        for candidate in [computerName, kernelHostName] {
            if let name = candidate?.trimmingCharacters(in: .whitespacesAndNewlines), !name.isEmpty {
                return name
            }
        }
        return lookup()
    }

    /// System Settings → General → Sharing's name (`scutil --get ComputerName`).
    static func systemComputerName() -> String? {
        #if canImport(SystemConfiguration)
        return SCDynamicStoreCopyComputerName(nil, nil) as String?
        #else
        return nil
        #endif
    }

    /// `gethostname(2)`: no resolver involved.
    static func systemKernelHostName() -> String? {
        var buffer = [CChar](repeating: 0, count: 256)
        guard gethostname(&buffer, buffer.count - 1) == 0 else { return nil }
        return String(cString: buffer)
    }

    /// `serverName` when it survives sanitising, else the host name without a
    /// trailing `.local` / `.localdomain`, else `"CodeRelay"`.
    static func resolveName(configured: String?, hostName: String) -> String {
        if let configured {
            let clean = LabelSanitizer.sanitize(configured)
            if !clean.isEmpty { return clean }
        }
        var host = hostName.trimmingCharacters(in: .whitespacesAndNewlines)
        for suffix in [".localdomain", ".local"] where host.hasSuffix(suffix) {
            host.removeLast(suffix.count)
            break
        }
        let clean = LabelSanitizer.sanitize(host)
        return clean.isEmpty ? fallbackName : clean
    }
}

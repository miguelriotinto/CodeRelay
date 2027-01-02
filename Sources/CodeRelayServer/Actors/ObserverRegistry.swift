import Foundation

struct ObserverRegistry<Callback> {
    /// Says whether the connection an observer belongs to is still up.
    typealias Liveness = @Sendable () -> Bool

    private var observers: [UUID: (tokenId: String, callback: Callback)] = [:]
    private var metadata: [UUID: (added: Date, isAlive: Liveness?)] = [:]

    @discardableResult
    mutating func add(tokenId: String, isAlive: Liveness? = nil, callback: Callback) -> UUID {
        let id = UUID()
        observers[id] = (tokenId: tokenId, callback: callback)
        metadata[id] = (added: Date(), isAlive: isAlive)
        return id
    }

    mutating func remove(id: UUID) {
        observers.removeValue(forKey: id)
        metadata.removeValue(forKey: id)
    }

    func forToken(_ tokenId: String) -> [(id: UUID, callback: Callback)] {
        observers.compactMap { key, value in
            value.tokenId == tokenId ? (id: key, callback: value.callback) : nil
        }
    }

    /// Removes observers older than `cutoff` whose connection is gone.
    ///
    /// Age alone is not staleness: a connection that simply stays up is older
    /// than any cutoff, and purging it cut a live client off from every push
    /// (activity, takeover, ended, rename) with nothing to tell it so. An
    /// observer registered without `isAlive` has nobody to vouch for it and is
    /// judged on age, as before.
    mutating func purgeStale(olderThan cutoff: Date) -> Int {
        let stale = metadata.filter { entry in
            entry.value.added < cutoff && !(entry.value.isAlive?() ?? false)
        }.map(\.key)
        for id in stale { remove(id: id) }
        return stale.count
    }

    var count: Int { observers.count }
}

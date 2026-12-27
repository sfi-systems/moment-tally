// Apple-only (#85): CloudKit does not exist on Linux; without it this file
// contributes nothing to the core build.
#if canImport(CloudKit)
import Foundation
import Observation

/// What a sync run is doing, for the Settings surface.
package enum SyncStatus: Equatable {
    case idle
    case syncing
    case error(String)
}

/// The trigger shell around CloudKitTransport: observable status for the
/// Settings surface, the periodic background cadence, the debounced kick
/// after local writes, and single-flight syncNow with one queued rerun.
/// (The shape is inherited from the retired self-hosted engine, #272.)
///
/// Owns the engine (the real adapter, or the tests' fake) strongly — the
/// transport's back-reference and the engine's delegate reference are both
/// weak, so this controller is what keeps the trio alive.
@MainActor
@Observable
package final class CloudSyncController {
    package let transport: CloudKitTransport
    package private(set) var engine: (any CloudSyncEngineControl)?

    package var status: SyncStatus = .idle
    package var lastSyncedAt: Date?
    /// Called after a run that changed local data, so the UI reloads.
    package var onLocalChange: () -> Void = {}

    @ObservationIgnored private var syncTask: Task<Bool, Never>?
    @ObservationIgnored private var kickTask: Task<Void, Never>?
    @ObservationIgnored private var periodicTask: Task<Void, Never>?
    @ObservationIgnored private var rerunRequested = false

    package init(store: LocalBackend) {
        transport = CloudKitTransport(store: store)
        lastSyncedAt = (try? store.syncServer())?.lastSyncedAt
    }

    /// Wire the engine in. Separate from init because the engine needs its
    /// delegate (the transport) before it exists — the caller creates the
    /// controller, points the engine's delegate at `transport`, then
    /// attaches.
    package func attach(engine: any CloudSyncEngineControl) {
        self.engine = engine
        transport.engine = engine
    }

    // MARK: Triggers

    /// The steady background cadence — the correctness floor. Pushes
    /// (#243) make a remote edit arrive sooner; this is what guarantees it
    /// arrives at all, so it stays on at the same interval.
    package func startPeriodicSync(every seconds: Double = 60) {
        periodicTask?.cancel()
        periodicTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(seconds))
                if Task.isCancelled { return }
                await self?.syncNow()
            }
        }
    }

    /// Cancel all scheduled work (disconnect).
    package func stop() {
        periodicTask?.cancel()
        kickTask?.cancel()
    }

    /// Debounced trigger for "something changed locally".
    package func kick(after seconds: Double = 3) {
        kickTask?.cancel()
        kickTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(seconds))
            if Task.isCancelled { return }
            await self?.syncNow()
        }
    }

    /// Run a sync immediately; if one is in flight, run another after it.
    ///
    /// - Returns: whether the run changed local data. A caller that must
    ///   answer the system for the work it asked for — the remote-
    ///   notification handlers of #243, which owe iOS a
    ///   `UIBackgroundFetchResult` — needs that answer; every other caller
    ///   discards it and reads `onLocalChange` instead. A call that only
    ///   queued a rerun behind an in-flight run reports `false`: it did no
    ///   work itself, and the run it queued reports for itself.
    @discardableResult
    package func syncNow() async -> Bool {
        if syncTask != nil {
            rerunRequested = true
            return false
        }
        let task = Task { await runOnce() }
        syncTask = task
        var changed = await task.value
        syncTask = nil
        if rerunRequested {
            rerunRequested = false
            let rerunChanged = await syncNow()
            changed = changed || rerunChanged
        }
        return changed
    }

    private func runOnce() async -> Bool {
        status = .syncing
        do {
            let changed = try await transport.syncNow()
            lastSyncedAt = Date()
            status = .idle
            if changed { onLocalChange() }
            return changed
        } catch {
            status = .error(error.localizedDescription)
            return false
        }
    }
}
#endif

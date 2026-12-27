// Apple-only (#85): CloudKit does not exist on Linux.
#if canImport(CloudKit)
import CloudKit
import Foundation
import MomentTallyCore
import OSLog

#if os(macOS)
import AppKit
#else
import UIKit
#endif

/// Push-driven iCloud sync (#243): the inbound trigger.
///
/// Every other trigger in the app is local — the 3 s debounced kick after a
/// write, the 60 s periodic loop, the iOS foreground-return kick (#317), the
/// CLI's cross-process nudge. All of them make *this* device send promptly;
/// none of them tells it that another device sent something. That gap is
/// what the user feels: on iOS, where there is no long-lived background
/// process, a Mac edit is only as fresh as the next time the phone is picked
/// up.
///
/// A silent CloudKit notification closes it. CKSyncEngine already owns the
/// subscription side — it discovers or creates a `CKDatabaseSubscription`
/// for the private database (CKSyncEngine.h: "If the engine doesn't find a
/// subscription, it automatically creates one to use") — but the sentence
/// after that is the one that matters here: "On receipt of a notification,
/// the engine schedules a sync operation." Scheduling is exactly what
/// `automaticallySync = false` turns off, and the adapter runs with it off
/// by design (CloudKitSyncAdapter's header: engine-scheduled syncs would
/// deliver events outside any `syncNow` run). So the push arrives and the
/// engine does nothing with it. The app delegates hand it to
/// `AppModel.handleRemoteNotification`, which runs one ordinary driven sync.
///
/// Pushes stay a latency optimization, never the correctness mechanism: the
/// periodic cadence and the kicks are untouched, and a build that cannot
/// receive a push behaves exactly as v1.2.0 did.
package enum CloudPush {
    /// Ask the system for an APNs registration, so the subscription's
    /// notifications have somewhere to land.
    ///
    /// Called from `AppModel.startCloudSync` rather than from either app
    /// delegate's launch hook: that is the one place both shells already
    /// agree sync is on, entitled and not a demo, so registration never
    /// happens in a build that would have nothing to do with it. This does
    /// not prompt — the alert prompt belongs to `UNUserNotificationCenter`
    /// authorization, which silent pushes do not use.
    @MainActor
    package static func register() {
        let environment = BuildEntitlements.pushEnvironment ?? "none"
        guard BuildEntitlements.pushAvailable else {
            log.log("not registering: cloudKit \(BuildEntitlements.cloudKitAvailable, privacy: .public), aps environment \(environment, privacy: .public)")
            return
        }
        log.log("registering for remote notifications, aps environment \(environment, privacy: .public)")
        #if os(macOS)
        NSApplication.shared.registerForRemoteNotifications()
        #else
        UIApplication.shared.registerForRemoteNotifications()
        #endif
    }

    /// The shared log for everything push-driven, on both platforms and in
    /// the adapter that saves the subscription. One category, at default
    /// level so `log show` keeps it, because #416 shipped a feature whose
    /// every step was invisible: nothing logged the registration, nothing
    /// logged the subscription, nothing logged an arriving push, and the
    /// only symptom of total failure was a latency figure that looked
    /// plausible. Reading all of it back is now one predicate:
    ///
    ///     log show --last 15m --predicate
    ///       'subsystem == "com.streetfortress.MomentTally"'
    package static let log = Logger(subsystem: "com.streetfortress.MomentTally",
                                    category: "CloudPush")

    /// Both shells call this when the system hands over a device token, so
    /// "registered" is distinguishable from "never asked". The token itself
    /// is never logged — we send no pushes, so it is of no use to us and
    /// none in a log.
    package static func noteRegistered(tokenBytes: Int) {
        log.log("registered for remote notifications (token \(tokenBytes, privacy: .public) bytes)")
    }

    /// Whether a notification payload is CloudKit telling us our own
    /// container changed — the only kind worth a sync run.
    ///
    /// The container identifier is the whole test, deliberately. The
    /// obvious stricter version — cast to `CKDatabaseNotification` and
    /// check `databaseScope == .private` — does not work: measured against
    /// the real parser (Xcode 27.2), a payload whose `ck` dictionary
    /// carries the `fet` key that a subscription-driven push uses comes
    /// back as a `CKRecordZoneNotification`, and no payload shape tried
    /// produced a `CKDatabaseNotification` at all. A predicate keyed on
    /// the subclass would therefore reject every real push and leave sync
    /// silently polled — the exact bug this issue exists to fix, and one
    /// that no simulator run would reveal (silent pushes do not reach the
    /// handler there, measured 2026-12-15).
    ///
    /// Matching the container alone is also enough on its own terms: any
    /// CloudKit push naming our container means something in it changed,
    /// and a sync is the right answer whatever subscription produced it.
    /// A false positive costs one extra run, which `syncNow` already
    /// single-flights.
    package static func isOurDatabaseChange(_ userInfo: [AnyHashable: Any]) -> Bool {
        guard let notification = CKNotification(fromRemoteNotificationDictionary: userInfo)
        else {
            log.log("push ignored: not a CloudKit payload")
            return false
        }
        let container = notification.containerIdentifier ?? "none"
        let subscription = notification.subscriptionID ?? "none"
        let ours = container == CloudKitSchema.containerId
        log.log("push for \(container, privacy: .public) via \(subscription, privacy: .public): \(ours ? "syncing" : "ignored", privacy: .public)")
        return ours
    }
}
#endif

// Apple-only (#85): CloudKit does not exist on Linux, and neither does the
// kit the predicate lives in.
#if canImport(MomentTallyKit) && canImport(CloudKit)
import CloudKit
import Foundation
import Testing
@testable import MomentTallyCore
@testable import MomentTallyKit

/// The one half of push-driven sync (#243) a test can reach: whether an
/// arriving payload is CloudKit telling us our container changed.
///
/// Worth testing precisely because the rest of the feature is unverifiable
/// here — a silent push does not reach the handler in the simulator
/// (measured 2026-12-15), so a wrong answer from this predicate would show
/// up as "sync is still polled", on a device, with nothing to point at. The
/// first version of it cast to `CKDatabaseNotification` and was wrong for
/// every real payload; these cases are the shapes that proved it.
@Suite struct CloudPushTests {

    /// The `ck` dictionary CloudKit wraps in the APNs payload. `cid` is the
    /// container, `fet` the sub-dictionary a subscription-driven push
    /// carries (and what makes the real parser return a notification at
    /// all), `dbs` the database scope, `sid` the subscription.
    private func payload(container: String,
                         fetch: [String: Any]? = ["sid": CloudKitSchema.subscriptionID,
                                                  "dbs": 2]) -> [AnyHashable: Any] {
        var ck: [String: Any] = ["cid": container, "nid": UUID().uuidString, "ce": 1]
        if let fetch { ck["fet"] = fetch }
        return ["aps": ["content-available": 1], "ck": ck]
    }

    @Test func ourContainersPushIsOurs() {
        #expect(CloudPush.isOurDatabaseChange(
            payload(container: CloudKitSchema.containerId)))
    }

    /// CloudKit coalesces and prunes; a payload that arrived without the
    /// subscription id still means our container changed.
    @Test func pushWithoutSubscriptionIdIsStillOurs() {
        #expect(CloudPush.isOurDatabaseChange(
            payload(container: CloudKitSchema.containerId, fetch: ["dbs": 2])))
    }

    @Test func anotherContainersPushIsNotOurs() {
        #expect(!CloudPush.isOurDatabaseChange(
            payload(container: "iCloud.com.example.Other")))
    }

    @Test func nonCloudKitPayloadIsNotOurs() {
        #expect(!CloudPush.isOurDatabaseChange(["aps": ["alert": "hello"]]))
        #expect(!CloudPush.isOurDatabaseChange([:]))
    }

    /// The regression the subclass version failed: a real subscription push
    /// parses as a record-zone notification, never as a
    /// `CKDatabaseNotification`. If this ever stops holding, the predicate
    /// is still right — but the comment explaining it is not.
    @Test func subscriptionPushIsNotADatabaseNotification() throws {
        let notification = try #require(CKNotification(
            fromRemoteNotificationDictionary: payload(
                container: CloudKitSchema.containerId)))
        #expect(notification is CKRecordZoneNotification)
        #expect(!(notification is CKDatabaseNotification))
    }
}
#endif

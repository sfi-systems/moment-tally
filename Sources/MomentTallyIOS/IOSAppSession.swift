#if os(iOS)
import MomentTallyKit
import UIKit

/// What the iOS app holds for the life of its process, outside any scene
/// (#374). The `AppModel` used to live in the root view's state, but the
/// Live Activity's Stop button can launch the app in the background, with
/// no scene and so no root view. The intent then needs the same model,
/// opened on the same store, that a scene connected later renders. Every
/// scene shares it, as the Mac's single `MomentTallyApp` does.
@MainActor
enum IOSAppSession {
    static let model = AppModel()
    static let liveActivities = LiveActivityController(model: model)
}

/// The launch hook for the Xcode shell's `@main` (ios/App): it runs in
/// every launch, a background one included, before the system performs
/// an intent.
@MainActor
public enum IOSAppLaunch {
    public static func configure() {
        IOSAppSession.liveActivities.start()
    }
}

/// The app delegate, attached by the Xcode shell's `@main` through
/// `@UIApplicationDelegateAdaptor` (ios/App/MomentTallyApp.swift). It
/// exists for one job: SwiftUI's `App` has no hook for a silent remote
/// notification, and push-driven sync (#243) needs one.
///
/// Public, like `IOSAppLaunch` and `MomentTallyRootView`, because the
/// Xcode app target sits outside the package boundary and `package`
/// symbols stop at it. It reaches the model the same way the Live
/// Activity's Stop intent does — `IOSAppSession.model`, the process's one
/// `AppModel` — which is what makes a push work in a launch with no scene
/// at all: the notification can start the app in the background, and
/// there is no root view then to own the model.
public final class IOSAppDelegate: NSObject, UIApplicationDelegate {
    /// Another device wrote something. One sync run, and an honest answer
    /// about it: iOS budgets background wake-ups by whether the app
    /// actually had work to do, so reporting `.newData` for a run that
    /// changed nothing spends credibility the next push needs.
    public func application(
        _ application: UIApplication,
        didReceiveRemoteNotification userInfo: [AnyHashable: Any]
    ) async -> UIBackgroundFetchResult {
        await IOSAppSession.model.handleRemoteNotification(userInfo) ? .newData : .noData
    }

    /// The token arrived, so this build can receive silent pushes. Logged
    /// because its absence is otherwise indistinguishable from never having
    /// asked (#243 follow-up).
    public func application(
        _ application: UIApplication,
        didRegisterForRemoteNotificationsWithDeviceToken token: Data
    ) {
        CloudPush.noteRegistered(tokenBytes: token.count)
    }

    /// No APNs token, so no silent pushes. Sync keeps working on its
    /// periodic cadence, the launch kick and the foreground-return kick
    /// (#317) — the floor pushes only sit on top of — so this is a log
    /// line, not something the user is told about.
    public func application(
        _ application: UIApplication,
        didFailToRegisterForRemoteNotificationsWithError error: Error
    ) {
        CloudPush.log.error("registration failed: \(error.localizedDescription, privacy: .public)")
    }
}
#endif

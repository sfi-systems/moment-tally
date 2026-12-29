/// The app's navigation vocabulary, shared across platforms (#124): on the
/// Mac these are the settings window's sections in toolbar order (raw value =
/// tab index, consumed by SettingsWindowManager's NSTabViewController); on
/// iOS they name the destinations the TabView/launcher routes to. Content
/// tabs first, then the one preferences tab (connection + behaviour).
import MomentTallyCore

package enum SettingsTab: Int, CaseIterable, Sendable {
    case launcher, tagSets, log, calendar, history, review, help, settings
}

package extension DemoScene {
    /// The section a capture scene (#425) is shot on. Both shells open it
    /// through their own navigation seam — the iOS root's tabs or canvas,
    /// the Mac's window tab — so the mapping lives once, here.
    var section: SettingsTab {
        switch self {
        case .launcher, .launcherPanel: .launcher
        case .log: .log
        case .calendarWeek: .calendar
        case .history30d: .history
        case .marks: .review
        case .tallies: .tagSets
        case .settings: .settings
        }
    }
}

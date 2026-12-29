#if os(iOS)
import SwiftUI
import MomentTallyCore
import MomentTallyKit

/// The touch Mark Review (#69 on the Mac, its iOS shape here), opening on
/// the whole vocabulary at a glance (#424): a row per mark key, its values
/// as chips in their value colors, so a drift such as `proj` beside
/// `project` shows before any tap. A chip opens its value's moments; the
/// key opens the list of its values, where counts and durations are. The
/// Mac edits by drag and shift-click; here a value swipes to
/// Move (which covers a respelling, #340), and a value's moments select with the standard checks
/// and move from the bottom bar. Every edit stages; the staged bar under
/// each screen opens the sheet that approves the batch (`TagReviewModel`,
/// shared with the Mac).
///
/// Lives under History (a toolbar button on the phone, a canvas section on
/// iPad): it cleans the marks the charts count.
struct IOSMarksView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    /// The key column, one width for every row so the chips share an edge.
    /// Fits "deliverable:" on the phone; a longer key takes a second line.
    @ScaledMetric(relativeTo: .footnote) private var compactKeyWidth: CGFloat = 78
    @ScaledMetric(relativeTo: .footnote) private var regularKeyWidth: CGFloat = 112
    @State private var contentWidth: CGFloat = .infinity

    private static let columnGap: CGFloat = 12
    /// Past this a row ends in a "+N" chip that opens the key's full list:
    /// the rows run most values first, so a key like `issue` with hundreds
    /// would otherwise push every other key off the first screens.
    private static let maxChips = 30

    /// At the accessibility text sizes the key goes above its chips.
    private var stacksKey: Bool { dynamicTypeSize.isAccessibilitySize }
    private var keyWidth: CGFloat {
        horizontalSizeClass == .regular ? regularKeyWidth : compactKeyWidth
    }
    /// `FlowLayout` asks each chip for its ideal width, so a value longer
    /// than the row has to be held to it here.
    private var maxChipWidth: CGFloat {
        max(60, stacksKey ? contentWidth : contentWidth - keyWidth - Self.columnGap)
    }

    var body: some View {
        let stats = model.review.keyStats
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                header(stats)
                LazyVStack(alignment: .leading, spacing: 16) {
                    ForEach(stats) { stat in
                        keyRow(stat)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { contentWidth = $0 }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
        }
        .overlay {
            if stats.isEmpty && !model.review.isScanning {
                ContentUnavailableView(String(localized: .marksNoMarks), systemImage: "tag.slash",
                                       description: Text(.marksNoMomentInThis))
                    // The range picker is under it, and is the way out.
                    .allowsHitTesting(false)
            }
        }
        .navigationTitle(String(localized: .commonMarks))
        .navigationBarTitleDisplayMode(.large)
        .refreshable { await model.review.scan() }
        .onChange(of: model.review.range) {
            Task { await model.review.scan() }
        }
        .task {
            // As on the Mac (#225): the first visit scans; later ones
            // rescan when an edit elsewhere made the snapshot stale.
            if !model.review.hasScanned { await model.review.scan() }
        }
        .rescansMarksWhenStale()
        .stagedChangesBar()
    }

    private func header(_ stats: [KeyStat]) -> some View {
        @Bindable var review = model.review
        return VStack(alignment: .leading, spacing: 10) {
            Picker(String(localized: .marksRange), selection: $review.range) {
                ForEach(TrailingRange.allCases) { range in
                    Text(range.shortLabel).tag(range)
                }
            }
            .pickerStyle(.segmented)
            HStack(spacing: 6) {
                Text(summary(stats))
                if review.isScanning {
                    ProgressView().controlSize(.mini)
                }
            }
            .font(.footnote)
            .foregroundStyle(.secondary)
            if let error = review.errorMessage {
                Text(error)
                    .font(.footnote)
                    .foregroundStyle(.red)
            }
        }
    }

    /// "17 keys · 236 moments · most values first".
    private func summary(_ stats: [KeyStat]) -> String {
        [String(localized: .commonKeyCount(stats.count)),
         String(localized: .commonMomentCount(model.review.scannedCount)),
         String(localized: .marksMostValuesFirst)].joined(separator: " · ")
    }

    private func keyRow(_ stat: KeyStat) -> some View {
        let layout = stacksKey
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2))
            : AnyLayout(HStackLayout(alignment: .top, spacing: Self.columnGap))
        return layout {
            keyLabel(stat)
            chips(stat)
        }
    }

    private func keyLabel(_ stat: KeyStat) -> some View {
        NavigationLink(value: MarksRoute.key(stat.key)) {
            Text(verbatim: "\(stat.key):")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.secondary)
                .lineLimit(2)
                .multilineTextAlignment(stacksKey ? .leading : .trailing)
                // The chip style's vertical padding: the key sits on the
                // first chip line's baseline.
                .padding(.vertical, 7)
                .frame(width: stacksKey ? nil : keyWidth, alignment: .trailing)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(verbatim: stat.key))
        .accessibilityValue(Text(.commonValueCount(stat.values.count)))
        .accessibilityAddTraits(.isHeader)
    }

    private func chips(_ stat: KeyStat) -> some View {
        // Never a "+1": the chip it stands for takes the same room.
        let shown = stat.values.count > Self.maxChips + 1
            ? stat.values.prefix(Self.maxChips) : stat.values[...]
        let hidden = stat.values.count - shown.count
        return FlowLayout(spacing: 6) {
            ForEach(shown) { value in
                let name = value.value.isEmpty ? String(localized: .marksNoValue) : value.value
                NavigationLink(value: MarksRoute.value(key: stat.key, value: value.value)) {
                    Text(verbatim: name)
                }
                .buttonStyle(QuickLabelChipStyle(
                    color: model.tagColor(for: stat.key, value: value.value), filled: true))
                .frame(maxWidth: maxChipWidth)
                .accessibilityLabel(Text(verbatim: "\(stat.key): \(name)"))
                .accessibilityValue(Text(.commonMomentCount(value.count)))
            }
            if hidden > 0 {
                NavigationLink(value: MarksRoute.key(stat.key)) {
                    Text(verbatim: "+\(hidden)")
                }
                .buttonStyle(QuickLabelChipStyle(color: .secondary))
                .accessibilityLabel(Text(.marksMoreValues(hidden)))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// A level of the Marks flow, pushed onto whichever NavigationStack hosts
/// it (the History tab's on the phone, the Marks canvas's on iPad).
enum MarksRoute: Hashable {
    case keys
    case key(String)
    case value(key: String, value: String)
}

/// The #225 freshness check, on every Marks screen rather than the first
/// alone. A screen deeper in the stack is the one that appears when the
/// user comes back from another tab — the keys screen under it never
/// re-appears, so a Log or Calendar edit made in between left the value
/// list showing the moment under its old mark. The moment sheet edits from
/// the value screen itself, so that screen must also follow
/// `spanDataVersion` while it's up.
private struct RescanMarksWhenStale: ViewModifier {
    @Environment(AppModel.self) private var model

    func body(content: Content) -> some View {
        content
            .task { await model.review.rescanIfStale() }
            .onChange(of: model.spanDataVersion) {
                Task { await model.review.rescanIfStale() }
            }
    }
}

extension View {
    func rescansMarksWhenStale() -> some View {
        modifier(RescanMarksWhenStale())
    }

    /// The Marks flow's destinations, for the stack that hosts it.
    func marksDestinations() -> some View {
        navigationDestination(for: MarksRoute.self) { route in
            switch route {
            case .keys: IOSMarksView()
            case .key(let key): IOSMarkKeyView(key: key)
            case .value(let key, let value): IOSMarkValueView(key: key, value: value)
            }
        }
    }
}
#endif

import Foundation
import GRDB

// MARK: - Activation

/// Demo mode (#39): the app running against a seeded, throwaway copy of its
/// data, for reproducible screenshots and a functional tour alongside Help.
/// Activated per launch — the choice is never persisted — by either:
///
///     MOMENTTALLY_DEMO=1 .build/debug/MomentTally
///     .build/debug/MomentTally --demo
///
/// Nothing a demo session does can touch real data: timespans, tag sets,
/// definitions and value colors live in `demo.sqlite` beside the real
/// database (rebuilt from scratch on every demo launch, dated relative to
/// now so "the past month" always looks current), and settings reads/writes
/// go to a scratch UserDefaults suite instead of the standard domain.
package enum DemoMode {
    package static var isActive: Bool {
        isActive(environment: ProcessInfo.processInfo.environment,
                 arguments: ProcessInfo.processInfo.arguments)
    }

    /// Split out so tests can probe the parsing without touching the process.
    /// Any non-empty value except "0" activates, so `MOMENTTALLY_DEMO=true`
    /// also works; the documented spelling is `=1`.
    package static func isActive(environment: [String: String], arguments: [String]) -> Bool {
        if let value = environment["MOMENTTALLY_DEMO"], !value.isEmpty, value != "0" {
            return true
        }
        return arguments.contains("--demo")
    }

    /// Whether a demo launch should start past the onboarding tour. The
    /// scratch defaults suite is wiped every demo launch, so the tour shows
    /// on each one — right for a demo, three clicks of overhead for every
    /// verify run. `MOMENTTALLY_DEMO_ONBOARDED=1` pre-marks it complete;
    /// only consulted in demo mode, so it can never touch the real flag.
    package static var skipsOnboarding: Bool {
        skipsOnboarding(environment: ProcessInfo.processInfo.environment)
    }

    package static func skipsOnboarding(environment: [String: String]) -> Bool {
        if let value = environment["MOMENTTALLY_DEMO_ONBOARDED"], !value.isEmpty, value != "0" {
            return true
        }
        return false
    }

    // MARK: Capture scenes (#425)

    /// The scene a demo launch stages before its first frame, so a
    /// screenshot loop needs no driver: `MOMENTTALLY_DEMO_SCENE=<id>` with
    /// one of `DemoScene`'s raw values. Read only in demo mode; an unknown
    /// value stages nothing. The shells apply it (the iOS root picks the
    /// tab or canvas, the launcher opens a card), the kit's `HistoryModel`
    /// sets the week, the Calendar mode and the History setup.
    package static var scene: DemoScene? {
        guard isActive else { return nil }
        return scene(environment: ProcessInfo.processInfo.environment)
    }

    package static func scene(environment: [String: String]) -> DemoScene? {
        environment["MOMENTTALLY_DEMO_SCENE"].flatMap(DemoScene.init(rawValue:))
    }

    /// The card whose quick marks the `launcher-panel` scene opens:
    /// `MOMENTTALLY_DEMO_CARD=<tally name>`, the seed's Side Project by
    /// default (its chips carry the repo pattern the story leads with).
    package static var sceneCard: String {
        sceneCard(environment: ProcessInfo.processInfo.environment)
    }

    package static func sceneCard(environment: [String: String]) -> String {
        let name = environment["MOMENTTALLY_DEMO_CARD"] ?? ""
        return name.isEmpty ? "Side Project" : name
    }

}

/// The capture scenes (#425), named after what the frame must show; the
/// raw values are the `MOMENTTALLY_DEMO_SCENE` spellings and the ids in
/// `captures/shots.yaml`.
package enum DemoScene: String, CaseIterable, Sendable {
    /// The launcher as it comes up: the seed's running timer, the card grid.
    case launcher
    /// The launcher with one card's quick-mark panel open (`sceneCard`).
    case launcherPanel = "launcher-panel"
    /// The Log on the most recent full seeded week.
    case log
    /// The Calendar in week mode on the most recent full seeded week.
    case calendarWeek = "calendar-week"
    /// History over the last 30 days: time by `type`, then by `client`.
    case history30d = "history-30d"
    /// The Mark Review's first screen.
    case marks
    /// The Tallies editor on its first tally. Not a storyboard beat: the
    /// website and the Mac App Store set show it.
    case tallies
    /// The Settings section, demo banner up. Not a beat either.
    case settings
}

// MARK: - Demo store

package extension LocalBackend {
    /// `demo.sqlite`, beside the real database — easy to find (and delete)
    /// but impossible to mistake for it.
    static func demoDatabaseURL() throws -> URL {
        try defaultDatabaseURL().deletingLastPathComponent()
            .appendingPathComponent("demo.sqlite")
    }

    /// Open the demo store, rebuilt from scratch: any previous demo database
    /// is deleted (journal siblings too, so a stale WAL can't resurrect last
    /// launch's rows), migrations run *without* the legacy-UserDefaults
    /// import — the user's real presets must not leak into the demo — and the
    /// seed is written dated relative to `now`.
    static func demo(at url: URL? = nil, now: Date = Date(),
                     calendar: Calendar = .current) throws -> LocalBackend {
        let url = try url ?? demoDatabaseURL()
        for suffix in ["", "-wal", "-shm", "-journal"] {
            try? FileManager.default.removeItem(atPath: url.path + suffix)
        }
        let backend = try LocalBackend(DatabaseQueue(path: url.path),
                                       databaseURL: url, legacyDefaults: nil)
        try DemoSeed.write(to: backend, now: now, calendar: calendar)
        return backend
    }
}

// MARK: - Seed content

/// The demo dataset, renovated for the onboarding "Pro-Moves" examples
/// (#172) and recast for the Moment Tally brand's broader audience (#27):
/// the persona is a freelance creative — photography and design work up
/// front, a full life around it. The launcher cast covers all fourteen of
/// the website's persona tiles as one plausible life (#189's five-card cull
/// is superseded: a full grid photographs better than an empty one, and the
/// breadth *is* the marketing message — only two cards are work-adjacent).
/// The scheme shows all three recommended patterns:
///
/// - **Quick-marks-only sets** (Cooking, Workout, Reading, Gardening,
///   Streaming): no preset marks, one chip per recipe/activity/book/bed/
///   show — easy to add or remove without touching history. Volunteering
///   is the inverse — one preset (`org: shelter`), no chips — the plain
///   one-tap card the touch launcher needs one of (#255).
/// - **Value-less marks** (Client Rebrand's `deliverable:`, Job Hunt's
///   `company:`): quick-starting one opens the popover editor with the
///   empty value focused, ready for a typed deliverable name (#149, #162).
/// - **Multi-client, multi-project sets** (Client Rebrand, Wedding Shoot,
///   Menu Shoot): `client:` + `project:` presets with `type:`/`meeting:`
///   quick marks, so History's combined view keeps real type × project,
///   type × client and meeting × client axes to group by. The single-mark
///   preset sets (Open Source, Side Project, Studying, Music Practice,
///   Language) hone the same way — a `type:` chip per start, and Music
///   Practice's `instrument: guitar` chip *replaces* the preset piano,
///   the same-key honing rule made visible.
///
/// Spans cover a trailing month — enough for the History range selector's
/// "Last 30 days" — with work-day clustering, overlaps, notes, evening and
/// weekend leisure spans, a running span, unlabelled ad-hoc spans, and a
/// deliberate `proj:` vs `project:` key drift for Mark Review to move
/// (`proj: menu-shoot` → `project: menu-shoot`).
///
/// Everything is deterministic given (`now`, `calendar`): past days carry
/// fixed templates chosen by weekday/weekend, today is laid out backwards
/// from `now`.
package enum DemoSeed {

    // MARK: Tag sets (Launcher cards / popover quick start)

    static let tagSets: [TagSet] = [
        // The multi-client pattern: `project:` + `client:` presets, with a
        // value-less `deliverable:` to fill in per start. `colorHex` sets
        // the card apart from its first mark here (#422): the chips keep the
        // project's pink, the card wears the cast's blue.
        TagSet(name: "Client Rebrand",
               tags: [TagRow(key: "project", value: "rebrand"),
                      TagRow(key: "client", value: "acme"),
                      TagRow(key: "deliverable", value: "")],
               symbolName: "paintbrush.pointed", colorHex: "#58a2ff"),
        // No override: this card borrows `project: menu-shoot`'s taxi
        // yellow, so the derivation rule stays visible on the grid.
        TagSet(name: "Menu Shoot",
               tags: [TagRow(key: "project", value: "menu-shoot"),
                      TagRow(key: "client", value: "violet-cafe")],
               symbolName: "fork.knife"),
        // The repo pattern, two sets deep (#422): a `repo:` preset and a
        // value-less `issue:` typed in per start, both honed by the same
        // `type:` trio. Side Project borrows the `repo:` key's amber;
        // Studio Site overrides, so two repos read apart on one grid.
        TagSet(name: "Studio Site",
               tags: [TagRow(key: "repo", value: "studio/site"),
                      TagRow(key: "issue", value: "")],
               symbolName: "macwindow", colorHex: "#2b7fb8"),
        TagSet(name: "Side Project",
               tags: [TagRow(key: "repo", value: "oss/moment-tally"),
                      TagRow(key: "issue", value: "")],
               symbolName: "chevron.left.forwardslash.chevron.right"),
        // Quick-marks-only sets: no presets, so the card takes `colorHex`.
        TagSet(name: "Cooking", symbolName: "frying.pan", colorHex: "#ffb02b"),
        TagSet(name: "Wellness", symbolName: "figure.run", colorHex: "#8fd041"),
        TagSet(name: "Reading", symbolName: "book", colorHex: "#4faee0"),
        // The second value-less card (with Client Rebrand's `deliverable:`):
        // starting it asks which post this moment belongs to.
        TagSet(name: "Writing",
               tags: [TagRow(key: "post", value: "")],
               symbolName: "pencil.line", colorHex: "#9b7be0"),
        // The near-white card: quick-marks-only, and its chips are bare
        // `type:` values with no identity key at all.
        TagSet(name: "Administration", symbolName: "filemenu.and.cursorarrow",
               colorHex: "#e4edea"),
        TagSet(name: "Language",
               tags: [TagRow(key: "lang", value: "spanish")],
               symbolName: "character.bubble", colorHex: "#c84b78"),
        TagSet(name: "Music Practice",
               tags: [TagRow(key: "instrument", value: "piano")],
               symbolName: "pianokeys", colorHex: "#6b4fb0"),
        TagSet(name: "Studying",
               tags: [TagRow(key: "course", value: "linear-algebra")],
               symbolName: "graduationcap", colorHex: "#9fd6f2"),
        TagSet(name: "Gardening", symbolName: "leaf", colorHex: "#9fe3b4"),
        TagSet(name: "Streaming", symbolName: "tv", colorHex: "#c9b0f0"),
        // The one set with a preset and *no* quick labels: the plain
        // one-tap start on touch (#255) needs a card that neither expands
        // nor hands off.
        TagSet(name: "Volunteering",
               tags: [TagRow(key: "org", value: "shelter")],
               symbolName: "heart", colorHex: "#fbafc6"),
    ]

    // MARK: Quick labels (popover / Launcher hover chips)

    /// Quick labels for every set, matched by name because the set ids are
    /// minted fresh on every reseed. The design engagement carries the
    /// `type:` trio (added from scratch — no `type:` is baked into any
    /// set); the photography engagements add `meeting:` chips so one hover
    /// covers desk work and appointments; the leisure sets are chips
    /// *only* — the whole set is its quick labels.
    package static func quickLabels(forSetNamed name: String) -> [TagRow]? {
        switch name {
        case "Client Rebrand":
            return [TagRow(key: "type", value: "design"),
                    TagRow(key: "type", value: "revisions"),
                    TagRow(key: "type", value: "invoicing")]
        case "Menu Shoot":
            return [TagRow(key: "type", value: "shoot"),
                    TagRow(key: "type", value: "editing"),
                    TagRow(key: "type", value: "retouching"),
                    TagRow(key: "meeting", value: "consult"),
                    TagRow(key: "meeting", value: "venue-visit"),
                    TagRow(key: "meeting", value: "delivery")]
        // Both repo sets carry the same trio on purpose: the chips name the
        // kind of work, the set names the repository.
        case "Studio Site", "Side Project":
            return [TagRow(key: "type", value: "planning"),
                    TagRow(key: "type", value: "review"),
                    TagRow(key: "type", value: "debugging")]
        case "Cooking":
            return [TagRow(key: "recipe", value: "sourdough"),
                    TagRow(key: "recipe", value: "focaccia"),
                    TagRow(key: "recipe", value: "pad-thai")]
        case "Wellness":
            return [TagRow(key: "activity", value: "bike"),
                    TagRow(key: "activity", value: "run"),
                    TagRow(key: "activity", value: "yoga")]
        case "Reading":
            return [TagRow(key: "book", value: "the-director"),
                    TagRow(key: "book", value: "crux"),
                    TagRow(key: "book", value: "the-wayfinder")]
        case "Writing":
            return [TagRow(key: "type", value: "drafting"),
                    TagRow(key: "type", value: "editing")]
        case "Administration":
            return [TagRow(key: "type", value: "invoicing"),
                    TagRow(key: "type", value: "email"),
                    TagRow(key: "type", value: "bookkeeping")]
        case "Language":
            return [TagRow(key: "type", value: "lesson"),
                    TagRow(key: "type", value: "flashcards")]
        case "Music Practice":
            // The guitar chip replaces the set's baked-in piano — the
            // same-key honing rule (`labels(applying:)`) on a hover chip.
            return [TagRow(key: "instrument", value: "guitar"),
                    TagRow(key: "type", value: "scales"),
                    TagRow(key: "type", value: "repertoire")]
        case "Studying":
            return [TagRow(key: "type", value: "lecture"),
                    TagRow(key: "type", value: "problem-sets")]
        case "Gardening":
            return [TagRow(key: "bed", value: "tomatoes"),
                    TagRow(key: "bed", value: "herbs"),
                    TagRow(key: "bed", value: "dahlias")]
        case "Streaming":
            return [TagRow(key: "show", value: "ted-lasso"),
                    TagRow(key: "show", value: "severance"),
                    TagRow(key: "show", value: "bake-off")]
        // Volunteering deliberately has none — see the set.
        default:
            return nil
        }
    }

    // MARK: Colors
    //
    // The persona palette (#27/#201) — the website's launcher.ts hexes, one
    // per persona tile. With the full fourteen-persona cast each tile's hex
    // now lands on its own chip key (or value, where two personas share a
    // key: `repo: primetime` vs `repo: side/app`), so the Launcher grid
    // photographs as the same spectrum the moment-tally.com persona ring
    // uses. The hero label — `project: wedding-shoot` and its spans
    // dominate the demo — carries a soft pink anchor.

    static let labelDefinitions: [LabelDefinition] = [
        LabelDefinition(key: "client", color: "#5856d6"),
        LabelDefinition(key: "project", color: "#609ada"),
        // Same color as `project` on purpose: the drifted key should look
        // like what it is — the same concept, misspelled — so the difference
        // shows up in Mark Review, not on every pill.
        LabelDefinition(key: "proj", color: "#609ada"),
        LabelDefinition(key: "deliverable", color: "#4c94fc"),
        LabelDefinition(key: "repo", color: "#ff9f57"),
        // The repo pattern's companion: a bare key whose value is typed in
        // per start, so it wears one hue across every repository.
        LabelDefinition(key: "issue", color: "#20ba46"),
        LabelDefinition(key: "post", color: "#9b7be0"),
        LabelDefinition(key: "course", color: "#42a5f5"),
        LabelDefinition(key: "recipe", color: "#ff9500"),
        LabelDefinition(key: "activity", color: "#9befe4"),
        LabelDefinition(key: "book", color: "#26a69a"),
        LabelDefinition(key: "instrument", color: "#493f4f"),
        LabelDefinition(key: "lang", color: "#30b0c7"),
        LabelDefinition(key: "bed", color: "#66bb6a"),
        LabelDefinition(key: "show", color: "#d84315"),
        LabelDefinition(key: "org", color: "#ec407a"),
        // The modifier axes deliberately sit outside the cast's ring —
        // muted slate and taupe, so an identity key always outshines the
        // axis honing it. Their *values* stay vivid via the overrides below.
        LabelDefinition(key: "type", color: "#546e7a"),
        LabelDefinition(key: "meeting", color: "#8d6e63"),
    ]

    /// Per-pair overrides, one hue per value so the color-by-value story
    /// reads at a glance — every `type:`/`meeting:` value its own slice in
    /// the History donuts, and the combined view's type × client and
    /// meeting × client pairings stay tellable-apart.
    static let valueColors: [String: String] = [
        ValueColorKey.join("project", "rebrand"): "#f2709c",
        ValueColorKey.join("project", "menu-shoot"): "#ffd60a",
        // Drift matches too — see `proj` above.
        ValueColorKey.join("proj", "menu-shoot"): "#ffd60a",
        ValueColorKey.join("client", "acme"): "#afd5ba",
        ValueColorKey.join("client", "violet-cafe"): "#c9b0f0",
        ValueColorKey.join("deliverable", "logo-v2"): "#42a5f5",
        ValueColorKey.join("deliverable", "style-guide"): "#5856d6",
        ValueColorKey.join("deliverable", "menu-board"): "#66bb6a",
        // Without these two a History donut grouped by `repo:` would come
        // out one flat orange — every value falling back to the key.
        ValueColorKey.join("repo", "oss/moment-tally"): "#ff9f57",
        ValueColorKey.join("repo", "studio/site"): "#2b7fb8",
        // The repo trio: pale enough to read on glass in the quick-mark
        // panel, far enough apart to tell in a donut.
        ValueColorKey.join("type", "planning"): "#f3e971",
        ValueColorKey.join("type", "review"): "#c3ed96",
        ValueColorKey.join("type", "debugging"): "#f3586e",
        ValueColorKey.join("type", "design"): "#4c94fc",
        ValueColorKey.join("type", "editing"): "#00add8",
        ValueColorKey.join("type", "revisions"): "#ff9500",
        ValueColorKey.join("type", "invoicing"): "#c9b0f0",
        ValueColorKey.join("type", "shoot"): "#ff2d55",
        ValueColorKey.join("type", "retouching"): "#c84b78",
        ValueColorKey.join("type", "lesson"): "#34c759",
        ValueColorKey.join("type", "lecture"): "#ffd60a",
        ValueColorKey.join("type", "problem-sets"): "#a262c5",
        ValueColorKey.join("type", "flashcards"): "#f6525c",
        ValueColorKey.join("type", "scales"): "#00c7be",
        ValueColorKey.join("type", "repertoire"): "#ff9f0a",
        ValueColorKey.join("type", "drafting"): "#9b7be0",
        ValueColorKey.join("type", "email"): "#8d6e63",
        ValueColorKey.join("type", "bookkeeping"): "#afd5ba",
        ValueColorKey.join("meeting", "check-in"): "#587dff",
        ValueColorKey.join("meeting", "consult"): "#30b0c7",
        ValueColorKey.join("meeting", "venue-visit"): "#66bb6a",
        ValueColorKey.join("meeting", "delivery"): "#ffd60a",
        ValueColorKey.join("recipe", "sourdough"): "#f7b060",
        ValueColorKey.join("recipe", "focaccia"): "#66bb6a",
        ValueColorKey.join("recipe", "pad-thai"): "#ff2d55",
        ValueColorKey.join("activity", "bike"): "#8fd041",
        ValueColorKey.join("activity", "run"): "#9befe4",
        ValueColorKey.join("activity", "yoga"): "#b39ddb",
        ValueColorKey.join("book", "the-director"): "#5856d6",
        ValueColorKey.join("book", "crux"): "#007aff",
        ValueColorKey.join("book", "the-wayfinder"): "#26a69a",
        // No `lang`/`course`/`org`/`post` overrides: their hero values
        // (`spanish`, `linear-algebra`, …) ride the key's own color.
    ]

    // MARK: Spans

    /// One seeded timespan; `end == nil` means running. Internal (and
    /// Hashable) so tests can compare generated seeds directly.
    struct SeedSpan: Hashable {
        let start: Date
        let end: Date?
        let labels: [SpanLabel]
        let note: String
    }

    /// One templated span within a past day, in minutes from that day's
    /// local midnight.
    private struct Draft {
        var startMinute: Int
        var durationMinutes: Int
        var labels: [SpanLabel] = []
        var note: String = ""
    }

    // Label shorthands for the templates.
    private static func engagement(_ client: String, _ project: String,
                                   _ key: String, _ value: String) -> [SpanLabel] {
        [SpanLabel(key: "client", value: client),
         SpanLabel(key: "project", value: project),
         SpanLabel(key: key, value: value)]
    }
    private static let rebrandDesign = engagement("acme", "rebrand", "type", "design")
    private static let rebrandRevisions = engagement("acme", "rebrand", "type", "revisions")
    private static let rebrandInvoicing = engagement("acme", "rebrand", "type", "invoicing")
    private static let rebrandCheckIn = engagement("acme", "rebrand", "meeting", "check-in")
    private static let menuEditing = engagement("violet-cafe", "menu-shoot", "type", "editing")
    private static let menuShooting = engagement("violet-cafe", "menu-shoot", "type", "shoot")
    private static let menuConsult = engagement("violet-cafe", "menu-shoot", "meeting", "consult")
    private static let menuDelivery = engagement("violet-cafe", "menu-shoot", "meeting", "delivery")
    // The drift pair: `proj:` where every other span says `project:` — Mark
    // Review's move fixture (`proj: menu-shoot` → `project:`).
    private static let driftEditing = [SpanLabel(key: "proj", value: "menu-shoot"),
                                       SpanLabel(key: "deliverable", value: "menu-board"),
                                       SpanLabel(key: "type", value: "editing")]
    private static let driftDesign = [SpanLabel(key: "proj", value: "menu-shoot"),
                                      SpanLabel(key: "deliverable", value: "menu-board"),
                                      SpanLabel(key: "type", value: "design")]
    private static func recipe(_ value: String) -> [SpanLabel] {
        [SpanLabel(key: "recipe", value: value)]
    }
    private static func activity(_ value: String) -> [SpanLabel] {
        [SpanLabel(key: "activity", value: value)]
    }
    private static func book(_ value: String) -> [SpanLabel] {
        [SpanLabel(key: "book", value: value)]
    }
    // The repo pattern (#422): one tally per repository, honed by a `type:`
    // chip and an `issue:` number typed in at the start. Two `repo:` sets on
    // purpose — the same key spread across sets, like `project:` above — and
    // the `type:` trio is the same on both, so History's type × repo axis
    // has something to say.
    private static func repoWork(_ repo: String, _ issue: String,
                                 _ type: String) -> [SpanLabel] {
        [SpanLabel(key: "repo", value: repo),
         SpanLabel(key: "issue", value: issue),
         SpanLabel(key: "type", value: type)]
    }
    private static let appPlanning = repoWork("oss/moment-tally", "142", "planning")
    private static let appDebugging = repoWork("oss/moment-tally", "142", "debugging")
    private static let appReview = repoWork("oss/moment-tally", "203", "review")
    private static let studioPlanning = repoWork("studio/site", "87", "planning")
    private static let studioReview = repoWork("studio/site", "87", "review")
    private static let studioDebugging = repoWork("studio/site", "41", "debugging")
    private static let problemSets = [SpanLabel(key: "course", value: "linear-algebra"),
                                      SpanLabel(key: "type", value: "problem-sets")]
    private static func piano(_ type: String) -> [SpanLabel] {
        [SpanLabel(key: "instrument", value: "piano"),
         SpanLabel(key: "type", value: type)]
    }
    private static let spanishLesson = [SpanLabel(key: "lang", value: "spanish"),
                                        SpanLabel(key: "type", value: "lesson")]
    // Administration is a quick-marks-only set: the whole set is its
    // `type:` chips, so its spans carry no identity key at all.
    private static func admin(_ type: String) -> [SpanLabel] {
        [SpanLabel(key: "type", value: type)]
    }
    private static func writing(_ post: String, _ type: String) -> [SpanLabel] {
        [SpanLabel(key: "post", value: post),
         SpanLabel(key: "type", value: type)]
    }
    private static func garden(_ value: String) -> [SpanLabel] {
        [SpanLabel(key: "bed", value: value)]
    }
    private static func show(_ value: String) -> [SpanLabel] {
        [SpanLabel(key: "show", value: value)]
    }
    private static func volunteer(_ value: String) -> [SpanLabel] {
        [SpanLabel(key: "org", value: value)]
    }

    /// Work-day templates, cycled chronologically across the trailing
    /// month's weekdays. Five-day weeks over a four-template cycle mean each
    /// week starts one variant later than the last, so no two charted weeks
    /// look identical — and any six consecutive days contain at least four
    /// weekdays, so every per-variant fixture (the overlap in B, the key
    /// drift in C, the untagged call in D) is launch-date-proof.
    private static let weekdayTemplates: [[Draft]] = [
        // A — a heads-down design day, app work after lunch, evening cooking.
        [
            Draft(startMinute: 570, durationMinutes: 30, labels: rebrandCheckIn,
                  note: "Round-two scope call"),
            Draft(startMinute: 600, durationMinutes: 105,
                  labels: engagement("acme", "rebrand", "deliverable", "logo-v2")
                      + [SpanLabel(key: "type", value: "design")],
                  note: "Deliverable typed straight into the quick start"),
            Draft(startMinute: 720, durationMinutes: 30, labels: admin("invoicing"),
                  note: "Monthly invoice + expenses"),
            Draft(startMinute: 780, durationMinutes: 120, labels: appDebugging,
                  note: "Quick-mark glass — overshoot on the lift"),
            Draft(startMinute: 900, durationMinutes: 30, labels: appPlanning,
                  note: "Issue typed in at the start"),
            Draft(startMinute: 960, durationMinutes: 60, labels: rebrandDesign),
            Draft(startMinute: 1050, durationMinutes: 30, labels: piano("scales"),
                  note: "Scales while the proofs exported"),
            Draft(startMinute: 1140, durationMinutes: 75, labels: recipe("pad-thai"),
                  note: "Weeknight pad thai"),
            Draft(startMinute: 1230, durationMinutes: 45, labels: appReview,
                  note: "Community PRs after dinner"),
        ],
        // B — appointments day, with a genuine overlap: the Acme check-in
        // call landed while the review queue was still running (the
        // multi-timer story, visible as shared columns in Calendar).
        [
            Draft(startMinute: 570, durationMinutes: 15, labels: menuConsult),
            Draft(startMinute: 600, durationMinutes: 60, labels: studioPlanning,
                  note: "Sitemap pass"),
            Draft(startMinute: 660, durationMinutes: 120, labels: studioReview,
                  note: "Review queue — long one"),
            Draft(startMinute: 735, durationMinutes: 30, labels: rebrandCheckIn,
                  note: "Check-in — review still going"),
            Draft(startMinute: 840, durationMinutes: 120, labels: menuEditing,
                  note: "Menu board comps"),
            Draft(startMinute: 990, durationMinutes: 30, labels: menuDelivery,
                  note: "Proof handoff"),
            Draft(startMinute: 1140, durationMinutes: 45, labels: activity("run")),
            Draft(startMinute: 1200, durationMinutes: 60, labels: studioDebugging,
                  note: "Studio site: contact form"),
        ],
        // C — the drift day: `proj:` where every other span says `project:`,
        // Mark Review's move-to-another-key fixture.
        [
            Draft(startMinute: 570, durationMinutes: 15, labels: studioPlanning),
            Draft(startMinute: 585, durationMinutes: 120, labels: driftEditing,
                  note: "Color pass on the menu set"),
            Draft(startMinute: 720, durationMinutes: 30,
                  labels: writing("anti-schedule", "drafting"),
                  note: "Draft over lunch"),
            Draft(startMinute: 780, durationMinutes: 60, labels: driftDesign),
            Draft(startMinute: 870, durationMinutes: 120,
                  labels: engagement("acme", "rebrand", "deliverable", "style-guide")
                      + [SpanLabel(key: "type", value: "design")],
                  note: "Style-guide pass"),
            Draft(startMinute: 1000, durationMinutes: 20, labels: appReview,
                  note: "Release notes"),
            Draft(startMinute: 1080, durationMinutes: 45, labels: spanishLesson,
                  note: "Conversation practice"),
            Draft(startMinute: 1170, durationMinutes: 90, labels: book("crux")),
        ],
        // D — a lighter day with an untagged phone call (the ad-hoc story:
        // a blank-timer span left as it was captured).
        [
            Draft(startMinute: 570, durationMinutes: 15, labels: menuConsult),
            Draft(startMinute: 600, durationMinutes: 150, labels: appDebugging,
                  note: "Push sync — the APNs claim"),
            Draft(startMinute: 810, durationMinutes: 30,
                  note: "Phone call — forgot the marks"),
            Draft(startMinute: 870, durationMinutes: 60, labels: menuShooting,
                  note: "Reshoots: two menu items"),
            Draft(startMinute: 945, durationMinutes: 45, labels: rebrandRevisions,
                  note: "Client notes, round three"),
            Draft(startMinute: 990, durationMinutes: 45, labels: problemSets,
                  note: "Problem set six"),
            Draft(startMinute: 1050, durationMinutes: 45, labels: activity("yoga")),
            Draft(startMinute: 1140, durationMinutes: 30,
                  labels: [SpanLabel(key: "lang", value: "spanish")],
                  note: "Flashcards before bed"),
        ],
    ]

    /// Weekend templates — leisure-only on purpose, so the History day bars
    /// show the work-day clustering and the life-side cards (Cooking,
    /// Wellness, Reading, Gardening, Streaming, Volunteering, Music
    /// Practice) own the weekends.
    private static let weekendTemplates: [[Draft]] = [
        [
            Draft(startMinute: 600, durationMinutes: 60, labels: activity("bike"),
                  note: "Morning loop"),
            Draft(startMinute: 690, durationMinutes: 45, labels: garden("tomatoes"),
                  note: "Tying up the tomatoes"),
            Draft(startMinute: 780, durationMinutes: 150, labels: recipe("sourdough"),
                  note: "Bake day — stretch and folds"),
            Draft(startMinute: 990, durationMinutes: 90, labels: book("the-director")),
            Draft(startMinute: 1140, durationMinutes: 60, labels: show("severance")),
        ],
        [
            Draft(startMinute: 585, durationMinutes: 30, labels: piano("repertoire"),
                  note: "Sunday piano before the run"),
            Draft(startMinute: 630, durationMinutes: 45, labels: activity("run")),
            Draft(startMinute: 720, durationMinutes: 90, labels: volunteer("shelter"),
                  note: "Adoption-day shift"),
            Draft(startMinute: 840, durationMinutes: 90, labels: recipe("focaccia"),
                  note: "Rosemary from the balcony"),
            Draft(startMinute: 945, durationMinutes: 30, labels: garden("herbs")),
            Draft(startMinute: 1020, durationMinutes: 60, labels: book("the-wayfinder"),
                  note: "One more chapter"),
            Draft(startMinute: 1110, durationMinutes: 75, labels: show("ted-lasso")),
        ],
    ]

    /// Today, laid out backwards from `now` (in minutes) so it always fits
    /// whatever the launch time is; a nil duration is a *running* span. The
    /// last powers the live menu-bar timer (#189 stopped the second runner —
    /// and the multi-timer popover story with it — for cleaner screenshots,
    /// leaving it as the 0-duration entry); the lesson span's extra
    /// `type: lesson` keeps it from matching the Language set exactly, so
    /// its Log row still shows the save-as-set ＋; the empty entry is
    /// today's ad-hoc unlabelled span.
    private static let todayTemplate: [(minutesBeforeNow: Int, durationMinutes: Int?,
                                        labels: [SpanLabel], note: String)] = [
        (220, 75, engagement("acme", "rebrand", "deliverable", "logo-v2")
             + [SpanLabel(key: "type", value: "design")], "Logo — round-two comps"),
        (130, 20, menuConsult, ""),
        (105, 15, [], ""),
        (80, 25, [SpanLabel(key: "lang", value: "spanish"),
                  SpanLabel(key: "type", value: "lesson")], "Tutor moved the lesson up"),
        (42, 0, appPlanning, ""),
        (9, nil, rebrandDesign, ""),
    ]

    /// The full seed for the trailing month: thirty templated past days
    /// (weekday variants cycled in chronological order, weekend days
    /// leisure-only) plus today anchored to `now`.
    static func spans(now: Date, calendar: Calendar = .current) -> [SeedSpan] {
        var result: [SeedSpan] = []
        var weekdayIndex = 0
        var weekendIndex = 0
        for offset in -30...(-1) {
            guard let day = calendar.date(byAdding: .day, value: offset, to: now) else { continue }
            let dayStart = calendar.startOfDay(for: day)
            let template: [Draft]
            if calendar.isDateInWeekend(day) {
                template = weekendTemplates[weekendIndex % weekendTemplates.count]
                weekendIndex += 1
            } else {
                template = weekdayTemplates[weekdayIndex % weekdayTemplates.count]
                weekdayIndex += 1
            }
            for draft in template {
                let start = dayStart.addingTimeInterval(TimeInterval(draft.startMinute * 60))
                result.append(SeedSpan(
                    start: start,
                    end: start.addingTimeInterval(TimeInterval(draft.durationMinutes * 60)),
                    labels: draft.labels, note: draft.note))
            }
        }
        for entry in todayTemplate {
            let start = now.addingTimeInterval(TimeInterval(-entry.minutesBeforeNow * 60))
            let end = entry.durationMinutes.map {
                start.addingTimeInterval(TimeInterval($0 * 60))
            }
            result.append(SeedSpan(start: start, end: end,
                                   labels: entry.labels, note: entry.note))
        }
        return result
    }

    /// Write the whole seed into `backend`, replacing whatever is there —
    /// every surface is replace-all, so re-seeding an existing demo store
    /// yields exactly the same state as a fresh one.
    static func write(to backend: LocalBackend, now: Date = Date(),
                      calendar: Calendar = .current) throws {
        try backend.saveTagSets(tagSets)
        try backend.replaceLabelDefinitions(labelDefinitions)
        try backend.saveValueColors(valueColors)
        try backend.replaceTimeSpans(with: spans(now: now, calendar: calendar))
    }
}

import Foundation
import MomentTallyActivity
#if os(macOS)
import AppKit
#else
import UIKit
#endif

/// Every icon a tally can wear, searchable (#205): the brand glyphs first,
/// then each SF Symbol the running system ships that also renders on the
/// apps' floor, each with Apple's own search terms. The picker's result list
/// is a `search` over this.
///
/// The names come from the system's own `CoreGlyphs.bundle` — the bundle the
/// SF Symbols app reads — so the list always agrees with what
/// `Image(systemName:)` can draw here: `name_availability.plist` is every
/// name and its release year, `symbol_search.plist` the terms ("coffee" for
/// cup.and.saucer), `name_aliases.strings` the renamed symbols' old names
/// and `symbol_restrictions.strings` the names Apple allows only in their
/// own meaning (the Apple logos, the feature marks), which are left out.
/// The path is undocumented, so a bundle that is missing or has changed
/// shape degrades to the brand glyphs alone, and the picker keeps its grid
/// and its typed-name check. Nothing is bundled and nothing is fetched.
///
/// A card syncs to the other platform, which may run an older OS, so only
/// the symbols released by iOS 17 / macOS 14 are offered: a symbol picked on
/// one device then renders on every supported device. The per-language
/// variants (`.ar`, `.hi`, …) are left out too, as the SF Symbols app does.
package struct SymbolCatalog: Sendable {

    package struct Entry: Hashable, Sendable {
        package let name: String
        /// The dotted components of `name`, what the matcher walks.
        package let components: [String]
        /// Apple's search terms, the name's old aliases, or the glyph's words.
        package let terms: [String]
        /// Set for a brand glyph, whose name is reserved rather than a symbol.
        package let glyph: BrandGlyph?
        /// `1.lane`, `00.circle`: a name that starts with a digit.
        package var numbered: Bool { name.first?.isNumber ?? false }

        package init(name: String, terms: [String] = [], glyph: BrandGlyph? = nil) {
            self.name = name
            self.components = name.split(separator: ".").map(String.init)
            self.terms = terms
            self.glyph = glyph
        }
    }

    package struct Match: Hashable, Sendable, Identifiable {
        package let entry: Entry
        package let score: Int
        /// The search term the query hit when the name itself did not, shown
        /// beside the name so "coffee" → cup.and.saucer explains itself.
        package let term: String?
        package var id: String { entry.name }
    }

    package let entries: [Entry]
    /// False when the system bundle was missing or unreadable and `entries`
    /// is the brand glyphs alone.
    package let hasSystemSymbols: Bool

    /// The apps' deployment floor, as `year_to_release` spells it.
    package static let floor = (iOS: 17.0, macOS: 14.0)

    /// The brand glyphs' entries: the reserved names, with the words a
    /// person would type for them.
    package static let brandEntries: [Entry] = [
        Entry(name: BrandGlyph.mark.rawValue,
              terms: ["tally", "mark", "count", "moment"], glyph: .mark),
        Entry(name: BrandGlyph.fort.rawValue,
              terms: ["fort", "castle", "keep", "pennant", "flag", "street fortress", "sfi"], glyph: .fort),
        Entry(name: BrandGlyph.estate.rawValue,
              terms: ["estate", "pyramid", "triangle", "fleet", "forts", "street fortress", "sfi"], glyph: .estate),
    ]

    /// The catalogue, read once off the main thread on first use (a few
    /// hundred kilobytes of plists); the picker awaits it.
    package static let shared: Task<SymbolCatalog, Never> =
        Task.detached(priority: .userInitiated) { SymbolCatalog.system() }

    /// Read the running system's bundle, or fall back to the brand glyphs.
    package static func system() -> SymbolCatalog {
        guard let bundle = Bundle(path: "/System/Library/CoreServices/CoreGlyphs.bundle"),
              let availability = plist(bundle, "name_availability", "plist") as? [String: Any],
              let symbols = availability["symbols"] as? [String: String],
              let releases = availability["year_to_release"] as? [String: [String: String]]
        else { return SymbolCatalog(entries: brandEntries, hasSystemSymbols: false) }
        return SymbolCatalog(
            symbols: symbols, releases: releases,
            search: plist(bundle, "symbol_search", "plist") as? [String: [String]] ?? [:],
            aliases: plist(bundle, "name_aliases", "strings") as? [String: String] ?? [:],
            restricted: Set((plist(bundle, "symbol_restrictions", "strings") as? [String: String] ?? [:]).keys))
    }

    private static func plist(_ bundle: Bundle, _ name: String, _ ext: String) -> Any? {
        // The Mac keeps the resources under Contents/Resources, iOS at the
        // bundle root; Bundle's lookup knows the layout of each.
        guard let url = bundle.url(forResource: name, withExtension: ext),
              let data = try? Data(contentsOf: url) else { return nil }
        return try? PropertyListSerialization.propertyList(from: data, format: nil)
    }

    package init(entries: [Entry], hasSystemSymbols: Bool) {
        self.entries = entries
        self.hasSystemSymbols = hasSystemSymbols
    }

    /// Build from the bundle's tables (a test hands in small ones).
    package init(symbols: [String: String], releases: [String: [String: String]],
                 search: [String: [String]], aliases: [String: String], restricted: Set<String>) {
        let allowedYears = Set(releases.compactMap { year, os -> String? in
            guard let ios = os["iOS"].flatMap(Double.init),
                  let mac = os["macOS"].flatMap(Double.init) else { return nil }
            return ios <= Self.floor.iOS && mac <= Self.floor.macOS ? year : nil
        })
        var oldNames: [String: [String]] = [:]
        for (old, new) in aliases { oldNames[new, default: []].append(old) }
        let system = symbols.compactMap { name, year -> Entry? in
            guard allowedYears.contains(year), !restricted.contains(name),
                  !Self.isLanguageVariant(name) else { return nil }
            return Entry(name: name,
                         terms: Self.terms(for: name, in: search) + (oldNames[name] ?? []).sorted())
        }
        self.entries = Self.brandEntries + system.sorted { $0.name < $1.name }
        self.hasSystemSymbols = true
    }

    /// Apple lists terms for a third of the names; a variant without its
    /// own (`cup.and.saucer.fill`, `figure.run.circle`) takes its longest
    /// prefix's, so "coffee" finds the filled cup too.
    static func terms(for name: String, in search: [String: [String]]) -> [String] {
        var components = name.split(separator: ".")
        while !components.isEmpty {
            if let terms = search[components.joined(separator: ".")] { return terms }
            components.removeLast()
        }
        return []
    }

    /// The suffixes of the per-language variants (`character.textbox.ar`,
    /// `textformat.size.hi`) and the mirrored ones (`.rtl`).
    static let languageSuffixes: Set<String> = [
        "ar", "bn", "el", "gu", "he", "hi", "ja", "km", "kn", "ko", "ml", "mr",
        "my", "or", "pa", "ru", "si", "ta", "te", "th", "zh", "rtl",
    ]

    static func isLanguageVariant(_ name: String) -> Bool {
        guard let last = name.split(separator: ".").last else { return false }
        return languageSuffixes.contains(String(last))
    }

    // MARK: Search

    /// The entries `query` matches, best first, at most `limit`. Each
    /// whitespace-separated word of the query must match on its own, so
    /// "figure run" narrows the way two fzf words do.
    package func search(_ query: String, limit: Int = 60) -> [Match] {
        let words = query.lowercased()
            .split(whereSeparator: \.isWhitespace).map(String.init)
        guard !words.isEmpty else { return [] }
        var found: [Match] = []
        for entry in entries {
            var total = 0
            var via: String?
            for word in words {
                guard let hit = Self.score(word, against: entry) else { total = -1; break }
                total += hit.score
                if via == nil { via = hit.term }
            }
            if total >= 0 { found.append(Match(entry: entry, score: total, term: via)) }
        }
        found.sort { a, b in
            if a.score != b.score { return a.score > b.score }
            // The numbered symbols (1.lane, 00.circle) come after the named.
            if a.entry.numbered != b.entry.numbered { return !a.entry.numbered }
            if a.entry.components.count != b.entry.components.count {
                return a.entry.components.count < b.entry.components.count
            }
            if a.entry.name.count != b.entry.name.count { return a.entry.name.count < b.entry.name.count }
            return a.entry.name < b.entry.name
        }
        return Array(found.prefix(limit))
    }

    /// How well one query word fits an entry, or nil. The bands, best first:
    /// the whole name, a prefix of it, a whole component ("run" is one, for
    /// figure.run), one of Apple's terms in full ("running" is one, for
    /// figure.run — above a component that merely starts with the word, so
    /// figure.run beats figure.roll.runningpace), a component's prefix, a
    /// term's prefix or word, a substring of the name, and last fzf's
    /// subsequence — every character in order, scored for compactness.
    static func score(_ word: String, against entry: Entry) -> (score: Int, term: String?)? {
        let name = entry.name
        if name == word { return (1000, nil) }
        if name.hasPrefix(word) { return (900 - min(name.count - word.count, 50), nil) }
        for (i, component) in entry.components.enumerated() where component == word {
            return (850 - 10 * i, nil)
        }
        // A term hit whose name also carries the word's stem ("run" in
        // figure.run, for "running") edges one whose name does not (lane).
        let stem = entry.components.contains { $0.count >= 3 && word.hasPrefix($0) } ? 25 : 0
        if let term = entry.terms.first(where: { $0 == word }) { return (800 + stem, term) }
        for (i, component) in entry.components.enumerated() where component.hasPrefix(word) {
            return (750 - 10 * i - min(component.count - word.count, 20), nil)
        }
        var best: (score: Int, term: String?)?
        for term in entry.terms {
            let score: Int
            if term.hasPrefix(word) { score = 700 + stem }
            else if term.split(separator: " ").contains(where: { $0.hasPrefix(word) }) { score = 680 + stem }
            else if term.contains(word) { score = 620 + stem }
            else { continue }
            if best.map({ score > $0.score }) ?? true { best = (score, term) }
        }
        if let best { return best }
        if name.contains(word) { return (500, nil) }
        if let score = subsequence(word, in: name) { return (score, nil) }
        return nil
    }

    /// fzf's match: each character of `word` appears in `name`, in order.
    /// Adjacent hits and a hit at the start of a component score up, a gap
    /// scores down — so "figrun" prefers figure.run to figure.roll.runic.
    static func subsequence(_ word: String, in name: String) -> Int? {
        var score = 100
        var previous: String.Index?
        var cursor = name.startIndex
        for character in word {
            guard let found = name[cursor...].firstIndex(of: character) else { return nil }
            if let previous {
                let gap = name.distance(from: previous, to: found) - 1
                score += gap == 0 ? 12 : -min(gap, 8)
            }
            if found == name.startIndex || name[name.index(before: found)] == "." { score += 15 }
            previous = found
            cursor = name.index(after: found)
        }
        return max(score, 1)
    }

    // MARK: Resolution

    /// Whether the system draws `name` as an SF Symbol. Cached: the launcher
    /// asks per card per render, and a miss is what `TagSetIcon` falls back
    /// from, so it must stay cheap.
    @MainActor private static var rendersCache: [String: Bool] = [:]

    @MainActor package static func renders(_ name: String) -> Bool {
        if let known = rendersCache[name] { return known }
        #if os(macOS)
        let ok = NSImage(systemSymbolName: name, accessibilityDescription: nil) != nil
        #else
        let ok = UIImage(systemName: name) != nil
        #endif
        rendersCache[name] = ok
        return ok
    }

    /// Everything `TagSetIcon` draws as itself: a brand glyph's reserved
    /// name, or a symbol this system renders.
    @MainActor package static func resolves(_ name: String) -> Bool {
        BrandGlyph(rawValue: name) != nil || renders(name)
    }
}

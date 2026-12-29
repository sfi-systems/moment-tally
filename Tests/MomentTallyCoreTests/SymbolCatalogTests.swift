// Apple-only (#85): the catalog lives in MomentTallyKit, which (like the
// SwiftUI beneath it) does not exist on Linux.
#if canImport(MomentTallyKit)
import Foundation
import Testing
import MomentTallyActivity
import MomentTallyCore
@testable import MomentTallyKit

/// The symbol picker's catalogue and matcher (#205): what the system tables
/// are filtered down to, and which result comes first for the queries a
/// person actually types.
@Suite struct SymbolCatalogTests {

    /// The core's reserved name and the glyph's are one string, kept in two
    /// modules because core cannot import the Apple-only glyph module.
    @Test func markNameIsTheCoreReservedName() {
        #expect(BrandGlyph.mark.rawValue == TagSet.markSymbol)
    }

    /// A small stand-in for the system's tables.
    static let fixture = SymbolCatalog(
        symbols: [
            "hammer": "2019", "hammer.fill": "2019", "hammer.circle": "2020",
            "figure.run": "2022", "figure.run.circle": "2022", "figure.walk": "2021",
            "figure.roll.runningpace": "2022", "1.lane": "2022", "lane": "2022",
            "clock": "2019", "cup.and.saucer": "2019", "cup.and.saucer.fill": "2019",
            "apple.logo": "2019",                 // restricted
            "character.textbox.ar": "2019",       // a per-language variant
            "newer.symbol": "2024",               // past the floor
            "later.point.release": "2023.2",      // iOS 17.2: past the floor too
            "star.leadinghalf.filled": "2021",
        ],
        releases: [
            "2019": ["iOS": "13.0", "macOS": "10.15"],
            "2020": ["iOS": "14.0", "macOS": "11.0"],
            "2021": ["iOS": "15.0", "macOS": "12.0"],
            "2022": ["iOS": "16.0", "macOS": "13.0"],
            "2023.2": ["iOS": "17.2", "macOS": "14.2"],
            "2024": ["iOS": "18.0", "macOS": "15.0"],
        ],
        search: [
            "figure.run": ["human", "outdoor run", "person", "running", "sports"],
            "figure.walk": ["human", "walking"],
            "1.lane": ["running"], "lane": ["running"],
            "cup.and.saucer": ["coffee", "drink", "tea"],
            "clock": ["history", "recent"],
        ],
        aliases: ["star.fill.left": "star.leadinghalf.filled"],
        restricted: ["apple.logo"])

    @Test func filtersToWhatEveryDeviceRenders() {
        let names = Set(Self.fixture.entries.map(\.name))
        #expect(!names.contains("apple.logo"))
        #expect(!names.contains("character.textbox.ar"))
        #expect(!names.contains("newer.symbol"))
        #expect(!names.contains("later.point.release"))
        #expect(names.contains("figure.run.circle"))
        // The brand glyphs lead, then the symbols by name.
        #expect(Self.fixture.entries.prefix(3).map(\.name) == BrandGlyph.allCases.map(\.rawValue))
    }

    @Test func variantsInheritTheirBaseTerms() {
        let filled = Self.fixture.entries.first { $0.name == "cup.and.saucer.fill" }
        #expect(filled?.terms == ["coffee", "drink", "tea"])
    }

    @Test func anOldNameFindsItsRenamedSymbol() {
        #expect(Self.fixture.search("star.fill.left").first?.entry.name == "star.leadinghalf.filled")
    }

    /// Seen on the Mac and the phone before the bands were ordered this
    /// way: "running" put figure.roll.runningpace first, then lane and the
    /// numbered lanes above figure.run, the symbol a person means.
    @Test func aTermFindsTheSymbolAndSaysWhich() {
        let running = Self.fixture.search("running")
        #expect(running.first?.entry.name == "figure.run")
        #expect(running.first?.term == "running")
        let names = running.map(\.entry.name)
        #expect(names.contains("figure.run.circle"))
        #expect(names.contains("figure.roll.runningpace"))
        #expect(names.firstIndex(of: "1.lane")! > names.firstIndex(of: "figure.run.circle")!)
        #expect(names.firstIndex(of: "lane")! > names.firstIndex(of: "figure.run.circle")!)
        #expect(names.firstIndex(of: "figure.roll.runningpace")! > names.firstIndex(of: "figure.run")!)
        #expect(!names.contains("clock"))
        #expect(Self.fixture.search("coffee").first?.entry.name == "cup.and.saucer")
    }

    @Test func exactNameOutranksItsVariants() {
        let names = Self.fixture.search("hammer").map(\.entry.name)
        #expect(names.first == "hammer")
        #expect(Set(names.dropFirst()) == ["hammer.fill", "hammer.circle"])
    }

    @Test func aSubsequenceStillMatches() {
        #expect(Self.fixture.search("fgrn").first?.entry.name == "figure.run")
        #expect(Self.fixture.search("zzz").isEmpty)
    }

    @Test func wordsNarrowTogether() {
        let names = Self.fixture.search("figure walk").map(\.entry.name)
        #expect(names == ["figure.walk"])
    }

    @Test func theBrandGlyphsAnswerToTheirWords() {
        #expect(Self.fixture.search("fort").first?.entry.glyph == .fort)
        #expect(Self.fixture.search("pyramid").first?.entry.glyph == .estate)
        #expect(Self.fixture.search("tally").first?.entry.glyph == .mark)
    }

    /// On a Mac the system bundle is there; the catalogue should be the real
    /// one, thousands of names, with the restricted ones gone.
    @Test func theSystemCatalogueLoads() async {
        let catalog = await SymbolCatalog.shared.value
        #expect(catalog.hasSystemSymbols)
        #expect(catalog.entries.count > 1000)
        let names = Set(catalog.entries.map(\.name))
        #expect(names.contains("hammer"))
        #expect(!names.contains("apple.logo"))
    }
}
#endif

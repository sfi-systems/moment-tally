import SwiftUI
import MomentTallyActivity
import MomentTallyCore

/// The launcher-card icon picker (#205): one page of presets — the brand
/// glyphs and a curated grid of SF Symbols — over a name field. Focus the
/// field and the grid gives way to a result list a few lines tall that
/// filters the whole `SymbolCatalog` as you type, fzf-style: the first
/// result is highlighted, the arrow keys move, Return picks, Escape puts
/// the grid back. The field is still a plain field for anyone who knows the
/// name: a name typed in full is taken when focus leaves it.
struct SymbolPicker: View {
    @Binding var selection: String?

    /// The field's text: the selection while browsing, the query while
    /// searching (it starts empty on focus, like fzf's prompt).
    @State private var query = ""
    @State private var matches: [SymbolCatalog.Match] = []
    @State private var highlighted = 0
    @FocusState private var searching: Bool

    /// The brand glyphs, then the symbols the personas and the walkthrough
    /// use — enough for most tallies without a search.
    static let presets: [String] = BrandGlyph.allCases.map(\.rawValue) + [
        "tag", "laptopcomputer", "terminal", "hammer", "wrench.and.screwdriver",
        "doc.text", "book", "graduationcap", "brain", "lightbulb",
        "person.2", "phone", "envelope", "bubble.left.and.bubble.right", "calendar",
        "cup.and.saucer", "fork.knife", "figure.walk", "figure.run", "bed.double",
        "house", "car", "cart", "globe", "leaf",
        "gamecontroller", "music.note", "paintbrush", "camera", "shippingbox",
    ]

    /// A pointer can hit 28 pt; a finger needs the 44 pt touch target. The
    /// tighter phone gap keeps seven tiles across an iPhone form row. The
    /// result list shows `rows` lines, about the grid's own height.
    #if os(iOS)
    private static let tile: CGFloat = 44
    private static let column: CGFloat = 44
    private static let gap: CGFloat = 2
    private static let glyph: CGFloat = 20
    private static let corner: CGFloat = 10
    private static let row: CGFloat = 40
    private static let rows: CGFloat = 4.5
    #else
    private static let tile: CGFloat = 28
    private static let column: CGFloat = 32
    private static let gap: CGFloat = 4
    private static let glyph: CGFloat = 15
    private static let corner: CGFloat = 6
    private static let row: CGFloat = 24
    private static let rows: CGFloat = 5.5
    #endif

    /// On the phone the page and the name field are two form rows (the
    /// Form splits a multi-view body into rows); the Mac keeps one block.
    @ViewBuilder
    var body: some View {
        #if os(iOS)
        page
            .padding(.vertical, 4)
        nameField
        #else
        VStack(alignment: .leading, spacing: 6) {
            page
            nameField
        }
        .padding(.vertical, 2)
        #endif
    }

    @ViewBuilder
    private var page: some View {
        if searching {
            results
        } else {
            grid
        }
    }

    // MARK: Presets

    /// The presets, plus the current choice when it is none of them, so a
    /// searched-for symbol stays in view, highlighted, after the pick.
    private var tiles: [String] {
        var tiles = Self.presets
        if let chosen = selection, !tiles.contains(chosen), SymbolCatalog.resolves(chosen) {
            tiles.append(chosen)
        }
        return tiles
    }

    private var grid: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: Self.column),
                                     spacing: Self.gap)],
                  spacing: Self.gap) {
            ForEach(tiles, id: \.self) { symbol in
                let selected = symbol == (selection ?? TagSet.markSymbol)
                Button {
                    selection = symbol
                } label: {
                    glyph(symbol)
                        .frame(width: Self.tile, height: Self.tile)
                        .background(
                            RoundedRectangle(cornerRadius: Self.corner)
                                .fill(selected ? Color.accentColor.opacity(0.25) : .clear))
                        .overlay(
                            RoundedRectangle(cornerRadius: Self.corner)
                                .strokeBorder(selected ? Color.accentColor : .clear))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.borderless)
                .accessibilityAddTraits(selected ? .isSelected : [])
                .help(symbol)
            }
        }
    }

    /// A tile's or a row's icon: the brand glyph for a reserved name (with
    /// its title for VoiceOver, which would otherwise read the raw name),
    /// else the symbol.
    @ViewBuilder
    private func glyph(_ symbol: String) -> some View {
        if let brand = BrandGlyph(rawValue: symbol) {
            BrandGlyphIcon(brand, size: Self.glyph, inset: Brand.symbolInset)
                .accessibilityLabel(String(localized: brand.title))
        } else {
            Image(systemName: symbol)
                #if os(iOS)
                .font(.system(size: Self.glyph))
                #endif
        }
    }

    // MARK: Results

    private var results: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 0) {
                    if matches.isEmpty {
                        Text(.symbolPickerNoMatches)
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, minHeight: Self.row, alignment: .leading)
                            .padding(.horizontal, 8)
                    }
                    ForEach(Array(matches.enumerated()), id: \.element.id) { index, match in
                        Button {
                            pick(match.entry.name)
                        } label: {
                            row(match, highlighted: index == highlighted)
                        }
                        .buttonStyle(.plain)
                        .id(match.id)
                    }
                }
            }
            .frame(height: Self.row * Self.rows)
            .onChange(of: highlighted) { _, index in
                if matches.indices.contains(index) { proxy.scrollTo(matches[index].id) }
            }
        }
    }

    private func row(_ match: SymbolCatalog.Match, highlighted: Bool) -> some View {
        HStack(spacing: 8) {
            glyph(match.entry.name)
                .frame(width: Self.tile, height: Self.row)
            if let brand = match.entry.glyph {
                Text(brand.title)
            } else {
                Text(verbatim: match.entry.name)
            }
            if let term = match.term {
                Text(verbatim: term)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .lineLimit(1)
        .padding(.horizontal, 4)
        .frame(maxWidth: .infinity, minHeight: Self.row, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: Self.corner)
                .fill(highlighted ? Color.accentColor.opacity(0.25) : .clear))
        .contentShape(Rectangle())
    }

    // MARK: The field

    private var nameField: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 4) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.secondary)
                TextField(String(localized: .symbolPickerSymbolName), text: $query,
                          prompt: Text(.symbolPickerSearchSymbols))
                    .focused($searching)
                    .autocorrectionDisabled()
                    #if os(iOS)
                    .textInputAutocapitalization(.never)
                    #else
                    .textFieldStyle(.roundedBorder)
                    #endif
                    .onSubmit(commit)
                    .onKeyPress(.downArrow) { move(1) }
                    .onKeyPress(.upArrow) { move(-1) }
                    .onKeyPress(.escape) { cancel(); return .handled }
                if !searching && !selectionResolves {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(.yellow)
                        .help(String(localized: .symbolPickerNoSfSymbolWith))
                }
            }
            if !searching && !selectionResolves {
                Text(.symbolPickerNotAKnownSf)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .onAppear { query = selection ?? "" }
        .onChange(of: selection) { _, chosen in
            if !searching { query = chosen ?? "" }
        }
        .onChange(of: searching) { _, now in
            if now { query = "" } else { settle() }
        }
        // Nil while browsing, so a selection change does not run a search;
        // the query once focus arrives, and again per keystroke.
        .task(id: searching ? query : nil) {
            guard searching else { return }
            let catalog = await SymbolCatalog.shared.value
            let typed = query
            let found = await Task.detached(priority: .userInitiated) {
                typed.trimmingCharacters(in: .whitespaces).isEmpty
                    ? Self.presetMatches(in: catalog)
                    : catalog.search(typed)
            }.value
            guard !Task.isCancelled else { return }
            matches = found
            highlighted = 0
        }
    }

    /// The empty prompt's list: the presets, so the list is never blank.
    nonisolated private static func presetMatches(in catalog: SymbolCatalog) -> [SymbolCatalog.Match] {
        let byName = Dictionary(catalog.entries.map { ($0.name, $0) }, uniquingKeysWith: { a, _ in a })
        return presets.map { name in
            SymbolCatalog.Match(entry: byName[name] ?? SymbolCatalog.Entry(name: name), score: 0, term: nil)
        }
    }

    /// Return takes the highlighted result; with none, the typed name
    /// settles on its own when focus leaves.
    private func commit() {
        if matches.indices.contains(highlighted) {
            pick(matches[highlighted].entry.name)
        } else {
            searching = false
        }
    }

    private func pick(_ symbol: String) {
        selection = symbol
        query = symbol
        searching = false
    }

    private func cancel() {
        query = selection ?? ""
        searching = false
    }

    /// Focus left without a pick: a name typed in full is taken; anything
    /// else was a half-typed search, and the field shows the selection
    /// again. An emptied field changes nothing — the mark tile is the way
    /// back to the default.
    private func settle() {
        let typed = query.trimmingCharacters(in: .whitespaces)
        if !typed.isEmpty, SymbolCatalog.resolves(typed) { selection = typed }
        query = selection ?? ""
    }

    private func move(_ delta: Int) -> KeyPress.Result {
        guard searching, !matches.isEmpty else { return .ignored }
        highlighted = min(max(highlighted + delta, 0), matches.count - 1)
        return .handled
    }

    /// Whether the current selection draws as itself. A bad name (a typo
    /// synced in from elsewhere) is flagged under the field; the card shows
    /// the mark in its place meanwhile.
    private var selectionResolves: Bool {
        selection.map(SymbolCatalog.resolves) ?? true
    }
}

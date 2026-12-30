// 이미 저장한 기록에서 상설 전시와 특별전을 다시 나눕니다. 작품 정보로 먼저 나눠 보여 주고, 확인한 뒤에만 저장합니다.
import GalleryCore
import SwiftData
import SwiftUI

struct VisitSplitView: View {
    let show: Exhibition
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var rows: [SavedSplit.Row] = []
    @State private var step: (text: String, done: Int, total: Int)? = ("작품을 살펴보고 있어요", 0, 0)

    private var special: Int { rows.filter(\.isSpecial).count }

    var body: some View {
        NavigationStack {
            Group {
                if let step { WorkingView(text: step.text, done: step.done, total: step.total) } else { list }
            }
            .navigationTitle("상설·특별전 나누기").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("취소") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("저장") { SavedSplit.apply(rows, to: show); try? context.save(); dismiss() }.disabled(step != nil || rows.isEmpty)
                }
            }
            .task {
                guard rows.isEmpty else { return }
                let made = await SavedSplit.propose(for: show) { step = ("어떤 작품인지 살펴보고 있어요", $0, $1) }
                guard !Task.isCancelled else { return }
                rows = made
                step = nil
            }
        }
    }

    private var list: some View {
        List {
            Section {
                Text("작가와 소장처를 보고 특별전 \(special)점, 상설 \(rows.count - special)점으로 나눠 봤어요. 틀린 것은 눌러 바꾼 뒤 저장하세요.")
                HStack {
                    Button("모두 특별전") { for index in rows.indices { rows[index].choose(true) } }
                    Spacer()
                    Button("모두 상설") { for index in rows.indices { rows[index].choose(false) } }
                }
                .buttonStyle(.bordered)
            } footer: { Text("특별전: \(show.title)") }
            ForEach($rows) { $row in
                HStack(spacing: 12) {
                    SquarePreview(data: row.artwork.cover?.preview).frame(width: 64)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(row.artwork.displayTitle).font(.subheadline.bold()).lineLimit(2)
                        if !row.artwork.artist.isEmpty { Text(row.artwork.artistName).font(.caption) }
                        SplitReason(reason: row.reason, needsCheck: row.needsCheck)
                        Picker("구분", selection: Binding(get: { row.isSpecial }, set: { row.choose($0) })) {
                            Text("상설").tag(false)
                            Text("특별전").tag(true)
                        }
                        .pickerStyle(.segmented)
                    }
                }
            }
        }
    }
}

/// 왜 이쪽으로 나눴는지. 확실하지 않으면 눈에 띄게 보여 줍니다.
struct SplitReason: View {
    let reason: String
    let needsCheck: Bool
    var body: some View {
        if needsCheck {
            Label(reason.isEmpty ? "확인해 주세요" : "확인해 주세요 · \(reason)", systemImage: "questionmark.circle").font(.caption).foregroundStyle(.orange)
        } else if !reason.isEmpty {
            Text(reason).font(.caption).foregroundStyle(.secondary)
        }
    }
}

@MainActor
enum SavedSplit {
    struct Row: Identifiable {
        let artwork: Artwork
        var isSpecial: Bool
        var reason = ""
        var needsCheck = false
        var id: UUID { artwork.uuid }
        mutating func choose(_ special: Bool) {
            isSpecial = special
            reason = ""
            needsCheck = false
        }
    }

    /// 이 전시회의 작품과, 같은 날 같은 곳에서 본 상설 작품
    static func artworks(for show: Exhibition) -> [Artwork] {
        let mine = show.artworks ?? [], days = Set(mine.compactMap(\.day))
        let rest = (show.place?.artworks ?? []).filter { $0.exhibition == nil && $0.day.map(days.contains) == true }
        return (mine + rest).sorted { ($0.takenAt ?? .distantFuture) < ($1.takenAt ?? .distantFuture) }
    }

    static func propose(for show: Exhibition, catalog: ArtworkCatalog = .shared, progress: (Int, Int) -> Void) async -> [Row] {
        let artworks = artworks(for: show), museum = show.place?.museum, title = show.title
        let clues = await ShowClues.load(for: museum, from: catalog)
        let known = Dictionary(await catalog.works(artworks.map(\.catalogID).filter { !$0.isEmpty }).map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        let unknown = artworks.filter { $0.catalogID.isEmpty && $0.artist.isEmpty && $0.cover?.preview != nil }
        if !unknown.isEmpty { await catalog.prepare(near: museum?.coordinate, artists: clues.artistIDs(in: [title])) }
        var photos: [SplitPhoto] = [], done = 0
        for artwork in artworks where !Task.isCancelled && artwork.modelContext != nil {
            var work = known[artwork.catalogID]
            if work == nil, artwork.catalogID.isEmpty, artwork.artist.isEmpty, let preview = artwork.cover?.preview {
                progress(done, unknown.count)
                work = await catalog.identify(preview).best
                done += 1
            }
            photos.append(clues.photo(takenAt: artwork.takenAt, work: work, artist: artwork.artist, year: artwork.year, label: artwork.labelText))
        }
        guard photos.count == artworks.count else { return [] }
        let guesses = VisitSplit.split(photos, shows: [title], visited: [0], artists: clues.artists.map(\.names))
        return zip(artworks, guesses).map { artwork, guess in
            Row(artwork: artwork, isSpecial: guess.place.map { $0 != .permanent } ?? (artwork.exhibition != nil), reason: guess.reason, needsCheck: guess.needsCheck)
        }
    }

    static func apply(_ rows: [Row], to show: Exhibition) {
        for row in rows where row.artwork.modelContext != nil && !row.artwork.isDeleted {
            row.artwork.exhibition = row.isSpecial ? show : nil
            if let place = show.place { row.artwork.place = place }
        }
    }
}

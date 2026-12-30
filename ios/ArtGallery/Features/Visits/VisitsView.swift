// 방문 기록: 날짜별 / 전시회별 / 미술관별 / 작가별로 모아 보고, 골라서 지우기
import GalleryCore
import SwiftData
import SwiftUI

struct Visit: Identifiable {
    let id: String
    let title: String
    let place: Place?
    let artworks: [Artwork]
    var show: Exhibition? { artworks[0].exhibition }
    var kindName: String { show == nil ? "상설·그 밖" : "특별전" }

    /// 같은 날 + 같은 전시회(또는 장소)는 한 번의 방문입니다.
    static func group(_ artworks: [Artwork]) -> [Visit] {
        let groups = Dictionary(grouping: artworks) { "\($0.day ?? "")|\(($0.exhibition?.uuid ?? $0.place?.uuid)?.uuidString ?? "")" }
        return groups.sorted { $0.key > $1.key }.map { key, list in
            Visit(id: key, title: list[0].exhibition?.title ?? list[0].place?.name ?? "장소 미정", place: list[0].place, artworks: list)
        }
    }
}

struct VisitsView: View {
    enum Mode: String, CaseIterable { case date = "날짜", exhibition = "전시회", place = "미술관", artist = "작가" }

    /// 목록의 한 줄
    private struct Entry: Identifiable {
        let id: String
        let title: String
        let lines: [String]
        let artworks: [Artwork]
        var isFavorite = false
        let route: Route
        var show: Exhibition?
        var place: Place?
    }

    @Query(sort: \Artwork.takenAt, order: .reverse) private var artworks: [Artwork]
    @Query(sort: \Exhibition.startDate, order: .reverse) private var exhibitions: [Exhibition]
    @Query(sort: \Place.name) private var places: [Place]
    @State private var mode = DemoData.visitsMode
    @State private var favoritesOnly = false
    @State private var isSelecting = DemoData.selectsVisits
    @State private var selected: Set<String> = []
    @State private var deleting: DeleteRequest?

    var body: some View {
        let sections = sections
        let entries = sections.flatMap(\.entries)
        NavigationStack {
            List {
                Picker("모아 보는 기준", selection: $mode) { ForEach(Mode.allCases, id: \.self) { Text($0.rawValue) } }
                    .pickerStyle(.segmented).listRowSeparator(.hidden)
                ForEach(sections, id: \.title) { section in
                    if section.title.isEmpty { ForEach(section.entries) { row($0) } } else { Section(section.title) { ForEach(section.entries) { row($0) } } }
                }
            }
            .listStyle(.plain)
            .overlay { if entries.isEmpty { ContentUnavailableView(favoritesOnly ? "즐겨찾기한 곳이 없어요" : "아직 기록이 없어요", systemImage: "building.columns") } }
            .navigationTitle("방문 기록")
            .toolbar {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    if hasFavorites, !isSelecting { FavoriteButton(isOn: $favoritesOnly).accessibilityLabel("즐겨찾기만 보기") }
                    if !entries.isEmpty || isSelecting { Button(isSelecting ? "완료" : "편집") { isSelecting.toggle(); selected = [] } }
                }
            }
            .safeAreaInset(edge: .bottom) { if isSelecting { deleteBar(entries) } }
            .onChange(of: mode) { selected = []; if !hasFavorites { favoritesOnly = false } }
            .onAppear { if DemoData.asksDelete, deleting == nil { ask(Array(entries.prefix(1))) } }
            .deleteRecords($deleting) { selected = []; isSelecting = false }
            .task(id: mode) { if mode == .artist { await ArtistDirectory.shared.load(for: artworks) } }
            .galleryDestinations()
        }
    }

    private var hasFavorites: Bool { mode == .exhibition || mode == .place }

    // MARK: 줄 만들기

    private var sections: [(title: String, entries: [Entry])] {
        switch mode {
        case .date:
            let months = Dictionary(grouping: Visit.group(artworks)) { String($0.id.prefix(7)) }.sorted { $0.key > $1.key }
            return months.map { _, list in
                (DateText.month(list[0].artworks[0].takenAt, timeZoneID: list[0].place?.timeZoneID), list.map { visit in
                    Entry(id: visit.id, title: visit.title,
                          lines: [visit.place == nil ? "" : visit.kindName, DateText.day(visit.artworks[0].takenAt, timeZoneID: visit.place?.timeZoneID),
                                  visit.place?.name == visit.title ? "" : visit.place?.name ?? "", visit.place?.cityLine ?? ""],
                          artworks: visit.artworks, route: .visit(visit))
                })
            }
        case .exhibition:
            return [("", exhibitions.filter { !favoritesOnly || $0.isFavorite }.map { show in
                Entry(id: show.uuid.uuidString, title: show.title, lines: [show.period, show.place?.name ?? ""], artworks: show.artworks ?? [], isFavorite: show.isFavorite, route: .exhibition(show), show: show)
            })]
        case .place:
            return [("", places.filter { !favoritesOnly || $0.isFavorite }.map { place in
                let count = place.exhibitions?.count ?? 0
                return Entry(id: place.uuid.uuidString, title: place.name, lines: [place.cityLine, count > 0 ? "전시회 \(count)개" : ""], artworks: place.artworks ?? [], isFavorite: place.isFavorite, route: .place(place), place: place)
            })]
        case .artist:
            return [("", ArtistDirectory.shared.groups(artworks).map { group in
                let spots = Set(group.artworks.compactMap { $0.place?.name }).sorted()
                return Entry(id: "artist|" + group.id, title: group.name, lines: [spots.prefix(2).joined(separator: ", ") + (spots.count > 2 ? " 외 \(spots.count - 2)곳" : "")],
                             artworks: group.artworks, route: .artist(group.artworks[0].artist))
            })]
        }
    }

    @ViewBuilder private func row(_ entry: Entry) -> some View {
        if isSelecting {
            let isOn = selected.contains(entry.id)
            Button { if selected.remove(entry.id) == nil { selected.insert(entry.id) } } label: {
                HStack(spacing: 12) {
                    Image(systemName: isOn ? "checkmark.circle.fill" : "circle").font(.title3).foregroundStyle(isOn ? Theme.accent : .secondary)
                    card(entry)
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain).accessibilityAddTraits(isOn ? .isSelected : [])
        } else {
            NavigationLink(value: entry.route) { card(entry) }
                .swipeActions { Button("지우기", systemImage: "trash") { ask([entry]) }.tint(.red) }
                .contextMenu { Button("지우기", systemImage: "trash", role: .destructive) { ask([entry]) } }
        }
    }

    private func card(_ entry: Entry) -> some View {
        HStack(spacing: 14) {
            SquarePreview(data: entry.artworks.lazy.compactMap { $0.cover?.preview }.first).frame(width: 84)
            VStack(alignment: .leading, spacing: 2) {
                HStack { Text(entry.title).font(.headline); if entry.isFavorite { Image(systemName: "heart.fill").font(.caption).foregroundStyle(Theme.accent) } }
                ForEach(entry.lines.filter { !$0.isEmpty }, id: \.self) { Text($0).font(.caption).foregroundStyle(.secondary) }
                Text("작품 \(entry.artworks.count)점").font(.caption)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    // MARK: 지우기

    private func deleteBar(_ entries: [Entry]) -> some View {
        let chosen = entries.filter { selected.contains($0.id) }
        return HStack {
            Button(chosen.count == entries.count ? "모두 풀기" : "모두 고르기") { selected = chosen.count == entries.count ? [] : Set(entries.map(\.id)) }
            Spacer()
            Button(chosen.isEmpty ? "지우기" : "\(chosen.count)개 지우기", role: .destructive) { ask(chosen) }
                .buttonStyle(.borderedProminent).tint(.red).disabled(chosen.isEmpty)
        }
        .padding().background(.bar)
    }

    private func ask(_ entries: [Entry]) {
        guard let first = entries.first else { return }
        deleting = DeleteRequest(title: entries.count == 1 ? "‘\(first.title)’ 기록을" : "고른 \(entries.count)개 기록을", artworks: entries.flatMap(\.artworks),
                                 exhibitions: entries.compactMap(\.show), places: entries.compactMap(\.place))
    }
}

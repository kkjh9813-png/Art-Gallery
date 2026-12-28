// 방문 기록: 날짜별 / 전시회별 / 미술관별로 모아 보기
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
    private enum Mode: String, CaseIterable { case date = "날짜", exhibition = "전시회", place = "미술관" }
    @Query(sort: \Artwork.takenAt, order: .reverse) private var artworks: [Artwork]
    @Query(sort: \Exhibition.startDate, order: .reverse) private var exhibitions: [Exhibition]
    @Query(sort: \Place.name) private var places: [Place]
    @State private var mode = Mode.date
    @State private var favoritesOnly = false

    var body: some View {
        NavigationStack {
            List {
                Picker("모아 보는 기준", selection: $mode) { ForEach(Mode.allCases, id: \.self) { Text($0.rawValue) } }
                    .pickerStyle(.segmented).listRowSeparator(.hidden)
                switch mode {
                case .date: dates
                case .exhibition:
                    ForEach(exhibitions.filter { !favoritesOnly || $0.isFavorite }) { show in
                        NavigationLink(value: Route.exhibition(show)) { card(show.title, [show.period, show.place?.name ?? ""], show.artworks ?? [], show.isFavorite) }
                    }
                case .place:
                    ForEach(places.filter { !favoritesOnly || $0.isFavorite }) { place in
                        let count = place.exhibitions?.count ?? 0
                        NavigationLink(value: Route.place(place)) { card(place.name, [place.cityLine, count > 0 ? "전시회 \(count)개" : ""], place.artworks ?? [], place.isFavorite) }
                    }
                }
            }
            .listStyle(.plain)
            .overlay { if isEmpty { ContentUnavailableView(favoritesOnly ? "즐겨찾기한 곳이 없어요" : "아직 기록이 없어요", systemImage: "building.columns") } }
            .navigationTitle("방문 기록")
            .toolbar { if mode != .date { FavoriteButton(isOn: $favoritesOnly).accessibilityLabel("즐겨찾기만 보기") } }
            .galleryDestinations()
        }
    }

    private var isEmpty: Bool {
        switch mode {
        case .date: artworks.isEmpty
        case .exhibition: !exhibitions.contains { !favoritesOnly || $0.isFavorite }
        case .place: !places.contains { !favoritesOnly || $0.isFavorite }
        }
    }

    private var dates: some View {
        let visits = Visit.group(artworks)
        let months = Dictionary(grouping: visits) { String($0.id.prefix(7)) }.sorted { $0.key > $1.key }
        return ForEach(months, id: \.key) { _, list in
            Section(DateText.month(list[0].artworks[0].takenAt, timeZoneID: list[0].place?.timeZoneID)) {
                ForEach(list) { visit in
                    NavigationLink(value: Route.visit(visit)) {
                        card(visit.title, [visit.place == nil ? "" : visit.kindName, DateText.day(visit.artworks[0].takenAt, timeZoneID: visit.place?.timeZoneID),
                                           visit.place?.name == visit.title ? "" : visit.place?.name ?? "", visit.place?.cityLine ?? ""], visit.artworks, false)
                    }
                }
            }
        }
    }

    private func card(_ title: String, _ lines: [String], _ artworks: [Artwork], _ isFavorite: Bool) -> some View {
        HStack(spacing: 14) {
            SquarePreview(data: artworks.lazy.compactMap { $0.cover?.preview }.first).frame(width: 84)
            VStack(alignment: .leading, spacing: 2) {
                HStack { Text(title).font(.headline); if isFavorite { Image(systemName: "heart.fill").font(.caption).foregroundStyle(Theme.accent) } }
                ForEach(lines.filter { !$0.isEmpty }, id: \.self) { Text($0).font(.caption).foregroundStyle(.secondary) }
                Text("작품 \(artworks.count)점").font(.caption)
            }
        }
    }
}

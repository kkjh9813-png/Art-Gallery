// 지도에 꽂는 핀: 미술관 하나 또는 전시회 하나, 그리고 눌렀을 때 나오는 작품 목록
import GalleryCore
import SwiftData
import SwiftUI

enum MapMode: String, CaseIterable { case place = "미술관별", exhibition = "전시회별" }

/// 화면에 그릴 값만 담습니다. 작품을 지운 직후에도 지워진 자료를 건드리지 않습니다.
struct Pin: Identifiable {
    let id: String
    let title: String
    /// 제목 아래 한 줄
    let note: String
    let placeID: UUID
    let count: Int
    let preview: Data?
    let coordinate: Coordinate

    /// 언제 만들어도 순서가 같습니다. 순서가 달라지면 지도가 새 자료로 여기고 처음 위치로 돌아갈 수 있습니다.
    static func make(_ places: [Place], by mode: MapMode) -> [Pin] {
        PinContent.all(places, by: mode).compactMap { item in
            guard let point = item.place.coordinate else { return nil }
            let shows = mode == .place ? Set(item.artworks.compactMap { $0.exhibition?.uuid }).count : 0
            let parts = [item.exhibition == nil ? "" : item.place.name, shows > 0 ? "전시회 \(shows)개" : "", "작품 \(item.artworks.count)점"]
            let title = item.exhibition?.title ?? (mode == .place ? item.place.name : item.place.name + " 상설·그 밖")
            return Pin(id: item.id, title: title, note: parts.filter { !$0.isEmpty }.joined(separator: " · "), placeID: item.place.uuid, count: item.artworks.count,
                       preview: item.artworks.lazy.compactMap { $0.cover?.preview }.first, coordinate: point)
        }
        .sorted { ($0.title, $0.id) < ($1.title, $1.id) }
    }
}

/// 핀 하나에 들어 있는 작품들
struct PinContent: Identifiable {
    let place: Place
    let exhibition: Exhibition?
    let artworks: [Artwork]
    var id: String { (exhibition?.uuid ?? place.uuid).uuidString }

    static func all(_ places: [Place], by mode: MapMode) -> [PinContent] {
        places.flatMap { place -> [PinContent] in
            guard let artworks = place.artworks, !artworks.isEmpty else { return [] }
            let sorted = artworks.sorted { ($0.takenAt ?? .distantPast) > ($1.takenAt ?? .distantPast) }
            if mode == .place { return [PinContent(place: place, exhibition: nil, artworks: sorted)] }
            return Dictionary(grouping: sorted) { $0.exhibition?.uuid }.values.map { PinContent(place: place, exhibition: $0[0].exhibition, artworks: $0) }
        }
    }
}

struct PinGroup: Identifiable {
    let pins: [Pin]
    var id: String { pins.map(\.id).joined() }
    /// 서로 떨어진 곳들이 합쳐져 있는지(같은 미술관의 전시회 여럿은 아님)
    var isSpread: Bool { pins.contains { $0.coordinate.meters(to: pins[0].coordinate) > 50 } }
}

struct PinView: View {
    let group: PinGroup
    let isSelected: Bool
    var body: some View {
        let count = group.pins.reduce(0) { $0 + $1.count }
        SquarePreview(data: group.pins.lazy.compactMap(\.preview).first).frame(width: 48)
            .clipShape(.rect(cornerRadius: 5)).padding(3).background(isSelected ? Theme.accent : Color.white, in: .rect(cornerRadius: 8)).shadow(radius: 3)
            .overlay(alignment: .topTrailing) {
                Text("\(count)").font(.caption.bold()).foregroundStyle(.white).padding(.horizontal, 7).padding(.vertical, 2)
                    .background(Color(red: 0.12, green: 0.35, blue: 0.31), in: .capsule).offset(x: 8, y: -8)
            }
            .accessibilityLabel("\(group.pins.map(\.title).joined(separator: ", ")), 작품 \(count)점")
    }
}

struct PinSheet: View {
    let group: PinGroup
    let mode: MapMode
    @Query private var places: [Place]
    @Environment(\.dismiss) private var dismiss

    private var items: [PinContent] {
        let all = PinContent.all(places, by: mode)
        return group.pins.compactMap { pin in all.first { $0.id == pin.id } }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 28) {
                    ForEach(items) { item in
                        VStack(alignment: .leading, spacing: 10) {
                            if let show = item.exhibition { NavigationLink(show.title, value: Route.exhibition(show)).font(.headline) } else { NavigationLink(item.place.name, value: Route.place(item.place)).font(.headline) }
                            Text([item.exhibition == nil ? "" : item.place.name, item.place.cityLine, item.exhibition?.period ?? ""].filter { !$0.isEmpty }.joined(separator: " · "))
                                .font(.caption).foregroundStyle(.secondary)
                            ArtworkGrid(artworks: item.artworks)
                        }
                    }
                }
                .padding()
            }
            .toolbar { Button("닫기") { dismiss() } }
            .galleryDestinations()
        }
        .presentationDetents([.medium, .large])
    }
}

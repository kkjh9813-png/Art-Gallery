// 지도: 다녀온 곳을 미술관별·전시회별로 묶어 보고, 주변 미술관도 찾습니다(Apple 지도).
import CoreLocation
import GalleryCore
import MapKit
import SwiftData
import SwiftUI

private struct Pin: Identifiable {
    let id: String
    let title: String
    let place: Place
    let exhibition: Exhibition?
    let artworks: [Artwork]
    let coordinate: Coordinate
}

private struct PinGroup: Identifiable {
    let pins: [Pin]
    var id: String { pins.map(\.id).joined() }
}

private extension Coordinate {
    var location: CLLocationCoordinate2D { CLLocationCoordinate2D(latitude: latitude, longitude: longitude) }
}

struct MapScreen: View {
    private enum Mode: String, CaseIterable { case place = "미술관별", exhibition = "전시회별" }
    @Query private var places: [Place]
    @State private var mode = Mode.place
    @State private var position = MapCameraPosition.automatic
    @State private var region: MKCoordinateRegion?
    @State private var opened: PinGroup?
    @State private var nearby: [Museum] = []
    @State private var notice: String?
    @State private var isSearching = false
    @State private var permission = LocationPermission()

    private var pins: [Pin] {
        places.flatMap { place -> [Pin] in
            guard let point = place.coordinate, let artworks = place.artworks, !artworks.isEmpty else { return [] }
            if mode == .place { return [Pin(id: place.uuid.uuidString, title: place.name, place: place, exhibition: nil, artworks: artworks, coordinate: point)] }
            return Dictionary(grouping: artworks) { $0.exhibition?.uuid }.values.map { list in
                let show = list[0].exhibition
                return Pin(id: (show?.uuid ?? place.uuid).uuidString, title: show?.title ?? place.name, place: place, exhibition: show, artworks: list, coordinate: point)
            }.sorted { $0.title < $1.title }
        }
    }
    /// 화면 너비의 약 1/8 안에 있는 핀은 하나로 합칩니다.
    private var groups: [PinGroup] { clusterPins(pins, radius: (region?.span.longitudeDelta ?? 1) / 8, at: \.coordinate).map(PinGroup.init) }

    var body: some View {
        Map(position: $position) {
            UserAnnotation()
            ForEach(groups) { group in
                Annotation(group.pins.count == 1 ? group.pins[0].title : "\(group.pins.count)곳", coordinate: group.pins[0].coordinate.location) {
                    Button { opened = group } label: { PinView(group: group) }
                }
            }
            ForEach(nearby) { museum in
                if let point = museum.coordinate { Marker(museum.name, systemImage: "building.columns", coordinate: point.location).tint(.gray) }
            }
        }
        .mapStyle(.standard(elevation: .realistic)) // 멀리서 보면 지구본이 됩니다.
        .onChange(of: pins.map(\.id), initial: true) { position = everything } // 새로 등록하면 다시 모두 보이게
        .safeAreaInset(edge: .bottom) { if !pins.isEmpty { overview } }
        .onMapCameraChange(frequency: .onEnd) { region = $0.region }
        .safeAreaInset(edge: .top) {
            VStack(spacing: 8) {
                Picker("묶는 기준", selection: $mode) { ForEach(Mode.allCases, id: \.self) { Text($0.rawValue) } }.pickerStyle(.segmented)
                HStack {
                    Button("이 지역 미술관 찾기", systemImage: "magnifyingglass") { Task { await searchHere() } }.disabled(isSearching || region == nil)
                    Button("내 위치", systemImage: "location") { goToMe() }
                    if !nearby.isEmpty { Button("지우기") { nearby = [] } }
                }
                .font(.subheadline)
                if let text = notice ?? missingText { Text(text).font(.caption).foregroundStyle(.secondary) }
            }
            .padding(10).background(.regularMaterial)
        }
        .sheet(item: $opened) { PinSheet(pins: $0.pins) }
    }

    /// 등록한 곳이 모두 보이는 카메라. 여러 대륙이면 지구본으로 물러나서 보여 줍니다.
    private var everything: MapCameraPosition { camera(for: pins) }

    private func camera(for pins: [Pin]) -> MapCameraPosition {
        guard let span = GeoSpan(covering: pins.map(\.coordinate)) else { return .automatic }
        if span.longitudeDelta > 50 || span.latitudeDelta > 60 {
            return .camera(MapCamera(centerCoordinate: span.center.location, distance: 32_000_000))
        }
        return .region(MKCoordinateRegion(center: span.center.location, span: MKCoordinateSpan(latitudeDelta: max(span.latitudeDelta * 1.6, 0.02),
                                                                                             longitudeDelta: max(span.longitudeDelta * 1.6, 0.02))))
    }

    private var countries: [(name: String, pins: [Pin])] {
        Dictionary(grouping: pins) { $0.place.country }.map { ($0.key.isEmpty ? "나라 미정" : $0.key, $0.value) }.sorted { $0.pins.count > $1.pins.count }
    }

    private func showEverything() { withAnimation { position = everything } }

    /// 등록한 곳을 한눈에: 나라가 여럿이면 나라별 작은 지도, 하나면 장소 이름을 나란히 보여 줍니다.
    private var overview: some View {
        ScrollView(.horizontal) {
            LazyHStack(spacing: 10) {
                Button(action: showEverything) { Label("모두 보기", systemImage: "globe.asia.australia") }.buttonStyle(.borderedProminent)
                if countries.count > 1 {
                    ForEach(countries, id: \.name) { country in
                        Button { withAnimation { position = camera(for: country.pins) } } label: {
                            VStack(spacing: 3) {
                                Map(initialPosition: camera(for: country.pins), interactionModes: []) {
                                    ForEach(country.pins) { Marker("", coordinate: $0.coordinate.location).tint(Theme.accent) }
                                }
                                .mapControlVisibility(.hidden).allowsHitTesting(false)
                                .frame(width: 128, height: 84).clipShape(.rect(cornerRadius: 8))
                                Text("\(country.name) \(Set(country.pins.map(\.place.uuid)).count)곳").font(.caption.bold())
                            }
                        }
                        .buttonStyle(.plain)
                    }
                } else {
                    ForEach(pins) { pin in
                        Button("\(pin.title) \(pin.artworks.count)") { withAnimation { position = camera(for: [pin]) } }.buttonStyle(.bordered).tint(.primary)
                    }
                }
            }
            .padding(.horizontal, 12).padding(.vertical, 8)
        }
        .scrollIndicators(.hidden)
        .frame(height: countries.count > 1 ? 124 : 52)
        .background(.regularMaterial)
    }

    private var missingText: String? {
        let missing = places.filter { $0.coordinate == nil && !($0.artworks ?? []).isEmpty }.map(\.name)
        if !missing.isEmpty { return "위치가 없는 곳: \(missing.joined(separator: ", ")). 방문 › 미술관에서 정해 주세요." }
        return pins.isEmpty ? "작품에 장소를 정하면 여기에 나타나요." : nil
    }

    private func searchHere() async {
        guard let region else { return }
        isSearching = true
        defer { isSearching = false }
        let center = Coordinate(latitude: region.center.latitude, longitude: region.center.longitude)
        do {
            nearby = try await PlaceSearch.museums(around: center, radius: region.span.latitudeDelta * 111_000 / 2)
            notice = nearby.isEmpty ? "이 지역에서 찾은 미술관이 없어요." : nil
        } catch {
            notice = "Apple 지도에 연결하지 못했어요."
        }
    }

    private func goToMe() {
        permission.request()
        if permission.isDenied { notice = "위치 접근이 꺼져 있어요. 설정 앱에서 켤 수 있습니다." } else { position = .userLocation(fallback: .automatic) }
    }
}

/// 지금 위치는 "내 위치"를 눌렀을 때만 묻고, 저장하지 않습니다.
private final class LocationPermission {
    private let manager = CLLocationManager()
    var isDenied: Bool { [.denied, .restricted].contains(manager.authorizationStatus) }
    func request() { if manager.authorizationStatus == .notDetermined { manager.requestWhenInUseAuthorization() } }
}

private struct PinView: View {
    let group: PinGroup
    var body: some View {
        let artworks = group.pins.flatMap(\.artworks)
        SquarePreview(data: artworks.lazy.compactMap { $0.cover?.preview }.first).frame(width: 48)
            .clipShape(.rect(cornerRadius: 5)).padding(3).background(.white, in: .rect(cornerRadius: 8)).shadow(radius: 3)
            .overlay(alignment: .topTrailing) {
                Text("\(artworks.count)").font(.caption.bold()).foregroundStyle(.white).padding(.horizontal, 7).padding(.vertical, 2)
                    .background(Color(red: 0.12, green: 0.35, blue: 0.31), in: .capsule).offset(x: 8, y: -8)
            }
            .accessibilityLabel("\(group.pins.map(\.title).joined(separator: ", ")), 작품 \(artworks.count)점")
    }
}

private struct PinSheet: View {
    let pins: [Pin]
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 28) {
                    ForEach(pins) { pin in
                        VStack(alignment: .leading, spacing: 10) {
                            if let show = pin.exhibition { NavigationLink(pin.title, value: Route.exhibition(show)).font(.headline) } else { NavigationLink(pin.title, value: Route.place(pin.place)).font(.headline) }
                            Text([pin.exhibition == nil ? "" : pin.place.name, pin.place.cityLine, pin.exhibition?.period ?? ""].filter { !$0.isEmpty }.joined(separator: " · "))
                                .font(.caption).foregroundStyle(.secondary)
                            ArtworkGrid(artworks: pin.artworks)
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

// 지도: 다녀온 곳을 미술관별·전시회별로 묶어 보고, 주변 미술관도 찾습니다(Apple 지도).
import CoreLocation
import GalleryCore
import MapKit
import SwiftData
import SwiftUI

extension Coordinate {
    var location: CLLocationCoordinate2D { CLLocationCoordinate2D(latitude: latitude, longitude: longitude) }
}

struct MapScreen: View {
    @Query private var places: [Place]
    @Query private var artworks: [Artwork]
    @State private var mode = MapMode.place
    /// 화면을 그릴 때마다 모든 작품을 훑지 않도록, 자료가 바뀔 때만 다시 만듭니다.
    @State private var pins: [Pin] = []
    @State private var selected: String?
    @State private var position = MapCameraPosition.automatic
    @State private var region: MKCoordinateRegion?
    @State private var opened: PinGroup?
    @State private var nearby: [Museum] = []
    @State private var notice: String?
    @State private var isSearching = false
    @State private var permission = LocationPermission()

    /// 화면 너비의 약 1/8 안에 있는 핀은 하나로 합칩니다.
    private var groups: [PinGroup] { clusterPins(pins, radius: (region?.span.longitudeDelta ?? 1) / 8, at: \.coordinate).map(PinGroup.init) }

    var body: some View {
        Map(position: $position) {
            UserAnnotation()
            ForEach(groups) { group in
                Annotation(group.pins.count == 1 ? group.pins[0].title : "\(group.pins.count)곳", coordinate: group.pins[0].coordinate.location) {
                    Button { tap(group) } label: { PinView(group: group, isSelected: group.pins.contains { $0.id == selected }) }
                }
            }
            ForEach(nearby) { museum in
                if let point = museum.coordinate { Marker(museum.name, systemImage: "building.columns", coordinate: point.location).tint(.gray) }
            }
        }
        .mapStyle(.standard(elevation: .realistic)) // 멀리서 보면 지구본이 됩니다.
        .onAppear(perform: reload)
        .onChange(of: [places.count, artworks.count]) { reload() }
        .onChange(of: mode) { selected = nil; reload() }
        .safeAreaInset(edge: .bottom) { if !pins.isEmpty { PlaceStrip(pins: pins, selected: selected, showAll: showEverything, go: go) } }
        .task { await demo() }
        .onMapCameraChange(frequency: .onEnd) { region = $0.region }
        .safeAreaInset(edge: .top) {
            VStack(spacing: 8) {
                Picker("묶는 기준", selection: $mode) { ForEach(MapMode.allCases, id: \.self) { Text($0.rawValue) } }.pickerStyle(.segmented)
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
        .sheet(item: $opened, onDismiss: reload) { PinSheet(group: $0, mode: mode) }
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

    /// 핀을 새로 만들고, 다녀온 곳이 늘거나 줄었을 때만 지도를 다시 맞춥니다.
    private func reload() {
        let before = Set(pins.map(\.placeID))
        pins = Pin.make(places, by: mode)
        if before != Set(pins.map(\.placeID)) { selected = nil; position = everything }
    }

    private func showEverything() {
        selected = nil
        move(to: everything, isFar: true)
    }

    /// 아래 목록에서 고른 곳으로 옮깁니다.
    private func go(to pin: Pin) {
        selected = pin.id
        let camera = MapCameraPosition.camera(MapCamera(centerCoordinate: pin.coordinate.location, distance: 1500))
        // 먼 곳까지 날아가는 동안에는 지도를 계속 새로 받느라 느립니다. 가까울 때만 부드럽게 움직입니다.
        let isNear = region.map { Coordinate(latitude: $0.center.latitude, longitude: $0.center.longitude).meters(to: pin.coordinate) < 30_000 && $0.span.longitudeDelta < 1 } ?? false
        move(to: camera, isFar: !isNear)
    }

    private func move(to camera: MapCameraPosition, isFar: Bool) {
        if isFar { position = camera } else { withAnimation(.easeInOut(duration: 0.6)) { position = camera } }
    }

    /// 여러 곳이 합쳐진 핀은 그곳들이 나뉘어 보이게 다가가고, 한 곳이면 작품을 엽니다.
    private func tap(_ group: PinGroup) {
        if group.isSpread { move(to: camera(for: group.pins), isFar: false) } else { selected = group.pins[0].id; opened = group }
    }

    /// 화면 확인용: 마지막 장소를 누른 것처럼 옮겨 봅니다.
    private func demo() async {
        guard DemoData.opensMapPlace else { return }
        try? await Task.sleep(for: .seconds(3))
        if let last = pins.last { go(to: last) }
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

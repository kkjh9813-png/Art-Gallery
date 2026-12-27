// 장소와 전시회 정보 고치기
import GalleryCore
import MapKit
import SwiftData
import SwiftUI

struct PlaceEditView: View {
    let place: Place
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var draft: Museum
    @State private var isPicking = false

    init(place: Place) {
        self.place = place
        _draft = State(initialValue: place.museum)
    }

    var body: some View {
        NavigationStack {
            Form {
                TextField("이름", text: $draft.name)
                TextField("도시", text: $draft.city)
                TextField("국가", text: $draft.country)
                Section("위치") {
                    PointPicker(point: $draft.coordinate).frame(height: 280).listRowInsets(EdgeInsets())
                    Button("이름으로 위치 찾기", systemImage: "magnifyingglass") { isPicking = true }
                    if draft.coordinate != nil { Button("위치 지우기", role: .destructive) { draft.coordinate = nil } }
                }
            }
            .navigationTitle("장소 수정").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("취소") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("저장") { place.apply(draft); try? context.save(); dismiss() }.disabled(draft.name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .sheet(isPresented: $isPicking) { PlacePickerView(near: draft.coordinate) { if let museum = $0 { draft = museum } } }
        }
    }
}

/// 지도를 눌러 위치 정하기
private struct PointPicker: View {
    @Binding var point: Coordinate?
    var body: some View {
        MapReader { reader in
            Map(initialPosition: point.map { .region(MKCoordinateRegion(center: CLLocationCoordinate2D(latitude: $0.latitude, longitude: $0.longitude), latitudinalMeters: 1500, longitudinalMeters: 1500)) } ?? .automatic) {
                if let point { Marker("여기", coordinate: CLLocationCoordinate2D(latitude: point.latitude, longitude: point.longitude)) }
            }
            .onTapGesture { position in
                if let found = reader.convert(position, from: .local) { point = Coordinate(latitude: found.latitude, longitude: found.longitude) }
            }
        }
    }
}

struct ExhibitionEditView: View {
    let exhibition: Exhibition
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var title: String
    @State private var hasPeriod: Bool
    @State private var start: Date
    @State private var end: Date
    private static let utc = TimeZone(identifier: "UTC")!

    init(exhibition: Exhibition) {
        self.exhibition = exhibition
        _title = State(initialValue: exhibition.title)
        _hasPeriod = State(initialValue: exhibition.startDate != nil || exhibition.endDate != nil)
        let first = exhibition.startDate ?? exhibition.endDate, last = exhibition.endDate ?? exhibition.startDate
        _start = State(initialValue: first.map { calendarDay($0, from: Self.utc, to: .current) } ?? .now)
        _end = State(initialValue: last.map { calendarDay($0, from: Self.utc, to: .current) } ?? .now)
    }

    var body: some View {
        NavigationStack {
            Form {
                TextField("제목", text: $title)
                Toggle("전시 기간", isOn: $hasPeriod)
                if hasPeriod {
                    DatePicker("시작일", selection: $start, displayedComponents: .date)
                    DatePicker("종료일", selection: $end, displayedComponents: .date)
                }
            }
            .navigationTitle("전시회 수정").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("취소") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("저장") {
                        exhibition.title = title
                        exhibition.startDate = hasPeriod ? calendarDay(start) : nil
                        exhibition.endDate = hasPeriod ? calendarDay(end) : nil
                        try? context.save()
                        dismiss()
                    }
                    .disabled(title.trimmingCharacters(in: .whitespaces).isEmpty || (hasPeriod && calendarDay(start) > calendarDay(end)))
                }
            }
        }
    }
}

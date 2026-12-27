// 국가·도시·장소·전시회·기간으로 거르기
import GalleryCore
import SwiftData
import SwiftUI

struct FilterView: View {
    @Binding var filter: ArtworkFilter
    @Query(sort: \Place.name) private var places: [Place]
    @Query(sort: \Exhibition.title) private var exhibitions: [Exhibition]
    @Environment(\.dismiss) private var dismiss

    private var inCountry: [Place] { places.filter { filter.country.isEmpty || $0.country == filter.country } }
    private var inCity: [Place] { inCountry.filter { filter.city.isEmpty || $0.city == filter.city } }
    private var shows: [Exhibition] {
        let ids = filter.placeID.map { [$0] } ?? inCity.map(\.uuid)
        return exhibitions.filter { show in show.place.map { ids.contains($0.uuid) } ?? false }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("장소") {
                    Picker("국가", selection: $filter.country) { options(places.map(\.country)) }
                    Picker("도시", selection: $filter.city) { options(inCountry.map(\.city)) }
                    Picker("미술관·장소", selection: $filter.placeID) {
                        Text("전체").tag(UUID?.none)
                        ForEach(inCity) { Text($0.name).tag(Optional($0.uuid)) }
                    }
                    Picker("전시회", selection: $filter.exhibitionID) {
                        Text("전체").tag(UUID?.none)
                        ForEach(shows) { Text($0.title).tag(Optional($0.uuid)) }
                    }
                }
                // 국가를 바꾸면 도시·장소 선택은 풀립니다.
                .onChange(of: filter.country) { filter.city = ""; filter.placeID = nil; filter.exhibitionID = nil }
                .onChange(of: filter.city) { filter.placeID = nil; filter.exhibitionID = nil }
                .onChange(of: filter.placeID) { filter.exhibitionID = nil }
                Section("찍은 날") {
                    DayField(title: "부터", day: $filter.from)
                    DayField(title: "까지", day: $filter.to)
                }
                Section { Button("조건 모두 지우기", role: .destructive) { filter = ArtworkFilter() } }
            }
            .navigationTitle("필터").navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("완료") { dismiss() } }
        }
    }

    @ViewBuilder private func options(_ values: [String]) -> some View {
        Text("전체").tag("")
        ForEach(Set(values).filter { !$0.isEmpty }.sorted(), id: \.self) { Text($0).tag($0) }
    }
}

/// 켜고 끌 수 있는 날짜 칸. 값은 'YYYY-MM-DD'
private struct DayField: View {
    let title: String
    @Binding var day: String?
    @State private var date = Date()
    var body: some View {
        Toggle(title, isOn: Binding(get: { day != nil }, set: { day = $0 ? dayKey(date, timeZoneID: nil) : nil }))
        if day != nil {
            DatePicker(title, selection: $date, displayedComponents: .date).labelsHidden()
                .onChange(of: date) { day = dayKey(date, timeZoneID: nil) }
        }
    }
}

// "어디서 보았나요?" 고르기. 사진 추가와 작품 수정에서 함께 씁니다.
import GalleryCore
import SwiftData
import SwiftUI

struct LocationChoice {
    enum Show: Hashable { case none, existing(UUID), new }
    var museum: Museum?
    var show: Show = .none
    var title = ""
    var hasPeriod = false
    var start = Date()
    var end = Date()

    init(museum: Museum? = nil, exhibition: Exhibition? = nil) {
        self.museum = museum
        if let exhibition { show = .existing(exhibition.uuid) }
    }

    var isValid: Bool {
        guard museum != nil, show == .new else { return true }
        return !title.trimmingCharacters(in: .whitespaces).isEmpty && (!hasPeriod || start <= end)
    }

    /// 필요하면 장소와 전시회를 만들어 돌려줍니다. 같은 이름과 도시의 장소가 있으면 그것을 씁니다.
    @MainActor func resolve(in context: ModelContext) -> (place: Place?, exhibition: Exhibition?) {
        guard let museum else { return (nil, nil) }
        let name = museum.name, city = museum.city
        let place: Place
        if let known = try? context.fetch(FetchDescriptor<Place>(predicate: #Predicate { $0.name == name && $0.city == city })).first {
            place = known
        } else {
            place = Place(museum)
            context.insert(place)
        }
        switch show {
        case .none: return (place, nil)
        case .existing(let id): return (place, place.exhibitions?.first { $0.uuid == id })
        case .new:
            let name = title.trimmingCharacters(in: .whitespaces)
            if let same = place.exhibitions?.first(where: { $0.title == name && (!hasPeriod || ($0.startDate == calendarDay(start) && $0.endDate == calendarDay(end))) }) {
                return (place, same) // 여러 묶음에 같은 전시회를 적었으면 하나로 씁니다.
            }
            let exhibition = Exhibition(title: name, startDate: hasPeriod ? calendarDay(start) : nil,
                                        endDate: hasPeriod ? calendarDay(end) : nil, place: place)
            context.insert(exhibition)
            return (place, exhibition)
        }
    }
}

struct LocationSection: View {
    @Binding var choice: LocationChoice
    /// 사진이 찍힌 위치. 가까운 미술관을 찾는 데 씁니다.
    let near: Coordinate?
    var header = "어디서 보았나요?"
    @Query private var places: [Place]
    @State private var isPicking = false

    private var shows: [Exhibition] {
        places.first { $0.name == choice.museum?.name && $0.city == choice.museum?.city }?.exhibitions?.sorted { $0.title < $1.title } ?? []
    }

    var body: some View {
        Section(header) {
            Button { isPicking = true } label: {
                HStack {
                    Text(choice.museum?.name ?? "장소 고르기")
                    Spacer()
                    Text([choice.museum?.city, choice.museum?.country].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: ", ")).foregroundStyle(.secondary)
                }
            }
            if choice.museum != nil {
                Picker("전시회", selection: $choice.show) {
                    Text("상설·해당 없음").tag(LocationChoice.Show.none)
                    ForEach(shows) { Text($0.title).tag(LocationChoice.Show.existing($0.uuid)) }
                    Text("새 전시회 추가").tag(LocationChoice.Show.new)
                }
                if choice.show == .new {
                    TextField("전시회 제목", text: $choice.title)
                    Toggle("전시 기간", isOn: $choice.hasPeriod)
                    if choice.hasPeriod {
                        DatePicker("시작일", selection: $choice.start, displayedComponents: .date)
                        DatePicker("종료일", selection: $choice.end, in: choice.start..., displayedComponents: .date)
                    }
                }
            }
        }
        .sheet(isPresented: $isPicking) {
            PlacePickerView(near: near) { museum in
                choice.museum = museum
                choice.show = .none
            }
        }
    }
}

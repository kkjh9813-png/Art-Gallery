// "어디서 보았나요?" 고르기. 사진 추가와 작품 수정에서 함께 씁니다.
import GalleryCore
import SwiftData
import SwiftUI

struct LocationChoice {
    enum Show: Hashable { case none, existing(UUID), found(FoundExhibition), new }
    var museum: Museum?
    var show: Show = .none
    /// 찍은 날 열리던 전시회로 찾은 것
    var found: [FoundExhibition] = []
    /// 포스터·입장권에서 읽은 후보
    var posters: [PosterReading] = []
    /// 이 장소에 등록해 둔 전시회 이름(묶음 이름 표시용)
    var registeredTitles: [UUID: String] = [:]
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
        case .found(let show): return (place, exhibition(show.title, show.start, show.end, at: place, in: context))
        case .new:
            return (place, exhibition(title.trimmingCharacters(in: .whitespaces), hasPeriod ? calendarDay(start) : nil, hasPeriod ? calendarDay(end) : nil, at: place, in: context))
        }
    }

    /// 여러 묶음에 같은 전시회를 적었으면 하나로 씁니다.
    @MainActor private func exhibition(_ title: String, _ start: Date?, _ end: Date?, at place: Place, in context: ModelContext) -> Exhibition {
        if let same = place.exhibitions?.first(where: { $0.title == title && (start == nil || ($0.startDate == start && $0.endDate == end)) }) { return same }
        let new = Exhibition(title: title, startDate: start, endDate: end, place: place)
        context.insert(new)
        return new
    }

    /// 읽은 이름을 "새 전시회" 칸에 채웁니다. 잘못 읽은 글자를 고칠 수 있게 바로 저장하지 않습니다.
    mutating func use(_ poster: PosterReading) {
        title = poster.title
        // 공개 자료에서 찾은 전시회와 같으면 정확한 이름이 있는 그쪽을 씁니다.
        if let same = found.first(where: { PosterReading(title: $0.title, start: $0.start, end: $0.end).isSame(as: poster) }) { show = .found(same); return }
        show = .new
        hasPeriod = poster.start != nil && poster.end != nil
        let utc = TimeZone(identifier: "UTC")!
        if let day = poster.start { start = calendarDay(day, from: utc, to: .current) }
        if let day = poster.end { end = calendarDay(day, from: utc, to: .current) }
    }

    /// 상설 전시로 바꿉니다. 찾아 둔 전시회와 포스터는 다시 고를 수 있게 남깁니다.
    mutating func makePermanent() {
        show = .none
        title = ""
        hasPeriod = false
    }

    /// 특별전으로 바꿉니다. 등록한 전시회, 읽은 포스터, 찾은 전시회 순서로 먼저 골라 둡니다.
    mutating func makeSpecial(registered: [Exhibition], on date: Date?) {
        guard show == .none else { return }
        let open = date.flatMap { exhibitionIndex(on: $0, periods: registered.map { ($0.startDate, $0.endDate) }, timeZoneID: museum?.timeZoneID) }
        if let open { show = .existing(registered[open].uuid) } else if let poster = posters.first { use(poster) } else if let best = found.first { show = .found(best) } else { show = .new }
    }

    /// 찍은 날 열리던 전시회를 찾아 목록에 넣습니다. 하나뿐이면 골라 둡니다.
    mutating func apply(_ result: (best: FoundExhibition?, all: [FoundExhibition])) {
        found = result.all
        if show == .none, let best = result.best { show = .found(best) }
    }
}

struct LocationSection: View {
    @Binding var choice: LocationChoice
    /// 사진이 찍힌 위치. 가까운 미술관을 찾는 데 씁니다.
    let near: Coordinate?
    /// 찍은 날. 그날 열리던 전시회를 찾는 데 씁니다.
    var date: Date?
    var header = "어디서 보았나요?"
    @Query private var places: [Place]
    @State private var isPicking = false
    @State private var isSearching = false
    @State private var message: String?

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
                Picker("상설·특별전", selection: Binding(get: { choice.show != .none }, set: { if $0 { choice.makeSpecial(registered: shows, on: date) } else { choice.makePermanent() } })) {
                    Text("상설·그 밖").tag(false)
                    Text("특별전").tag(true)
                }
                .pickerStyle(.segmented)
                if choice.show != .none { Picker("전시회", selection: $choice.show) {
                    ForEach(shows) { Text($0.title).tag(LocationChoice.Show.existing($0.uuid)) }
                    ForEach(offered, id: \.self) { Text("\($0.title) (\($0.period))").tag(LocationChoice.Show.found($0)) }
                    Text("새 전시회 추가").tag(LocationChoice.Show.new)
                } }
                if choice.show == .new {
                    TextField("전시회 제목", text: $choice.title)
                    Toggle("전시 기간", isOn: $choice.hasPeriod)
                    if choice.hasPeriod {
                        DatePicker("시작일", selection: $choice.start, displayedComponents: .date)
                        DatePicker("종료일", selection: $choice.end, in: choice.start..., displayedComponents: .date)
                    }
                }
                if let museum = choice.museum, let date, ExhibitionFinder().canSearch(museum) {
                    Button { Task { await search(museum, date) } } label: {
                        HStack { Text("이날 열린 전시회 찾기"); if isSearching { Spacer(); ProgressView() } }
                    }
                    .disabled(isSearching)
                }
                PosterRows(choice: $choice, date: date)
                if let message { Text(message).font(.footnote).foregroundStyle(.secondary) }
            }
        }
        .sheet(isPresented: $isPicking) {
            PlacePickerView(near: near) { museum in
                choice.museum = museum
                choice.show = .none
                choice.found = []
                choice.posters = []
                message = nil
            }
        }
    }

    /// 찾은 것 가운데 이미 등록한 전시회는 두 번 보여 주지 않습니다.
    private var offered: [FoundExhibition] {
        choice.found.filter { item in choice.show == .found(item) || !shows.contains { $0.title == item.title && $0.startDate == item.start } }
    }

    private func search(_ museum: Museum, _ date: Date) async {
        isSearching = true
        defer { isSearching = false }
        do {
            let result = try await ExhibitionFinder().find(at: museum, on: date)
            guard choice.museum == museum else { return } // 찾는 사이 장소를 바꿨으면 버립니다.
            choice.apply(result)
            message = result.all.isEmpty ? "이날 열린 전시회를 찾지 못했어요. 「특별전」을 골라 직접 적을 수 있어요."
                : result.best != nil ? nil : "전시회 \(result.all.count)개를 찾았어요. 「특별전」을 누르고 「전시회」에서 골라 주세요."
        } catch { message = ExhibitionFinder.explain(error) }
    }
}

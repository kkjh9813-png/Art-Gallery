// 작품 정보 직접 고치기
import GalleryCore
import SwiftData
import SwiftUI

struct ArtworkEditView: View {
    let artwork: Artwork
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var text: Fields
    @State private var hasDate: Bool
    @State private var date: Date
    @State private var location: LocationChoice
    @State private var includesSameVisit = true

    private struct Fields: Equatable { var title, artist, year, medium, period, about, features, lookFor, parts, background, label: String }

    init(artwork: Artwork) {
        self.artwork = artwork
        _text = State(initialValue: Fields(title: artwork.title, artist: artwork.artist, year: artwork.year, medium: artwork.medium, period: artwork.period,
                                           about: artwork.about, features: artwork.features.joined(separator: "\n"), lookFor: artwork.lookFor.joined(separator: "\n"), parts: artwork.parts.joined(separator: "\n"),
                                           background: artwork.background, label: artwork.labelText))
        _hasDate = State(initialValue: artwork.takenAt != nil)
        _date = State(initialValue: artwork.takenAt ?? .now)
        _location = State(initialValue: LocationChoice(museum: artwork.place?.museum, exhibition: artwork.exhibition))
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("기본 정보") {
                    TextField("제목", text: $text.title)
                    TextField("작가", text: $text.artist)
                    TextField("제작 연도", text: $text.year)
                    TextField("재료·기법", text: $text.medium)
                    TextField("사조·시대", text: $text.period)
                }
                Section("찍은 날짜와 시간") {
                    Toggle("날짜 있음", isOn: $hasDate)
                    if hasDate { DatePicker("찍은 때", selection: $date).environment(\.timeZone, zone(location.museum?.timeZoneID)) }
                }
                LocationSection(choice: $location, near: nil, date: hasDate ? date : nil)
                if canGroupVisit {
                    Section {
                        Toggle("같은 날 찍은 \(artwork.sameVisitWithoutExhibition.count)점도 함께 묶기", isOn: $includesSameVisit)
                    } footer: { Text("같은 날 이곳에서 찍었고 아직 전시회가 없는 작품을 이 전시회로 묶어요.") }
                }
                Section("작품 설명") { TextField("설명", text: $text.about, axis: .vertical) }
                Section("부분별 의미 (한 줄에 \"부분: 뜻\")") { TextField("예: 다리: 일본 판화에 대한 관심", text: $text.parts, axis: .vertical) }
                Section("특징 (한 줄에 하나씩)") { TextField("특징", text: $text.features, axis: .vertical) }
                Section("이렇게 보세요 (한 줄에 하나씩)") { TextField("감상 포인트", text: $text.lookFor, axis: .vertical) }
                Section("배경 이야기") { TextField("배경", text: $text.background, axis: .vertical) }
                Section("명판에 적힌 글") { TextField("명판", text: $text.label, axis: .vertical) }
            }
            .navigationTitle("작품 정보 수정").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("취소") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("저장", action: save).disabled(!location.isValid) }
            }
        }
    }

    private var canGroupVisit: Bool {
        location.show != .none && location.museum == artwork.place?.museum && !artwork.sameVisitWithoutExhibition.isEmpty
    }

    private func save() {
        let others = canGroupVisit && includesSameVisit ? artwork.sameVisitWithoutExhibition : [] // 날짜를 고치기 전 기준으로 찾습니다.
        func lines(_ value: String) -> [String] { value.split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty } }
        if text.about != artwork.about { artwork.isAIWritten = false }
        if text.background != artwork.background { artwork.backgroundSource = "" }
        artwork.title = text.title
        artwork.artist = text.artist
        artwork.year = text.year
        artwork.medium = text.medium
        artwork.period = text.period
        artwork.about = text.about
        artwork.features = lines(text.features)
        artwork.lookFor = lines(text.lookFor)
        if lines(text.parts) != artwork.parts { artwork.partsSource = "" }
        artwork.parts = lines(text.parts)
        artwork.background = text.background
        artwork.labelText = text.label
        artwork.takenAt = hasDate ? date : nil
        let target = location.resolve(in: context)
        artwork.place = target.place
        artwork.exhibition = target.exhibition
        if let exhibition = target.exhibition { for other in others { other.exhibition = exhibition } }
        try? context.save()
        dismiss()
    }
}

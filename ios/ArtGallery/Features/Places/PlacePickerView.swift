// 장소 고르기: 내 장소 → 가까운 미술관 → 앱에 든 목록 → Apple 지도 검색 → 직접 입력
import GalleryCore
import SwiftData
import SwiftUI

struct PlacePickerView: View {
    let near: Coordinate?
    let onPick: (Museum?) -> Void
    @Query(sort: \Place.name) private var places: [Place]
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var nearby: [Museum] = []
    @State private var results: [Museum] = []
    @State private var notice: String?

    private func matches(_ list: [Museum]) -> [Museum] {
        text.isEmpty ? list : list.filter { "\($0.name) \($0.city) \($0.country)".localizedCaseInsensitiveContains(text) }
    }

    var body: some View {
        NavigationStack {
            List {
                rows("내 장소", matches(places.map(\.museum)))
                if text.isEmpty { rows("사진을 찍은 곳 근처", nearby) }
                rows("Apple 지도에서 찾은 곳", results)
                if !text.isEmpty {
                    Section {
                        Button("Apple 지도에서 ‘\(text)’ 찾기", systemImage: "magnifyingglass") { Task { await search() } }
                        Button("‘\(text)’ 이름으로 새로 만들기", systemImage: "plus") { pick(Museum(name: text, coordinate: near)) }
                    } footer: { if let notice { Text(notice) } }
                    rows("앱에 든 미술관", matches(MuseumDirectory.all))
                }
                Button("장소 비워 두기", role: .destructive) { pick(nil) }
            }
            .searchable(text: $text, placement: .navigationBarDrawer(displayMode: .always), prompt: "미술관이나 전시장 이름")
            .onSubmit(of: .search) { Task { await search() } }
            .onChange(of: text) { results = []; notice = nil }
            .navigationTitle("장소 고르기").navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("취소") { dismiss() } }
            .task { if let near { nearby = (try? await PlaceSearch.museums(around: near, radius: 1000)) ?? [] } }
        }
    }

    @ViewBuilder private func rows(_ title: String, _ list: [Museum]) -> some View {
        if !list.isEmpty {
            Section(title) {
                ForEach(list) { museum in
                    Button { pick(museum) } label: {
                        VStack(alignment: .leading) {
                            Text(museum.name).foregroundStyle(.primary)
                            Text([museum.city, museum.country].filter { !$0.isEmpty }.joined(separator: ", ")).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
            }
        }
    }

    private func pick(_ museum: Museum?) { onPick(museum); dismiss() }

    private func search() async {
        guard !text.isEmpty else { return }
        do {
            results = try await PlaceSearch.byName(text)
            notice = results.isEmpty ? "찾은 곳이 없어요." : nil
        } catch {
            notice = "찾은 곳이 없거나 연결하지 못했어요."
        }
    }
}

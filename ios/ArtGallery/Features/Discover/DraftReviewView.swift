// 저장 전 확인: 사진 종류와 장소·전시회를 고친 뒤 저장합니다.
import GalleryCore
import PhotosUI
import SwiftData
import SwiftUI

struct ReviewRequest: Identifiable {
    enum Source { case suggestion(VisitSuggestion), picked([PhotosPickerItem]) }
    let id = UUID()
    let source: Source
}

struct DraftReviewView: View {
    let request: ReviewRequest
    @Environment(LibraryScanner.self) private var scanner
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query private var exhibitions: [Exhibition]
    @State private var drafts: [DraftPhoto] = []
    @State private var location = LocationChoice()
    @State private var isLoading = true
    @State private var isSaving = false
    @State private var failed = 0
    @State private var errorMessage: String?

    private var included: Int { drafts.filter(\.isIncluded).count }
    private var timeZoneID: String? { location.museum?.timeZoneID }

    var body: some View {
        NavigationStack {
            Form {
                if isLoading {
                    ProgressView("사진을 읽고 있어요")
                } else {
                    LocationSection(choice: $location, near: drafts.compactMap(\.coordinate).first)
                    Section {
                        ForEach($drafts) { $draft in DraftRow(draft: $draft, timeZoneID: timeZoneID) }
                    } header: { Text("사진 \(included)장") } footer: {
                        VStack(alignment: .leading) {
                            Text("명판과 추가 컷은 바로 앞 작품과 한 묶음이 됩니다. 명판의 글은 저장할 때 읽습니다.")
                            if failed > 0 { Text("\(failed)장은 읽지 못해 뺐어요.") }
                        }
                    }
                }
                if let errorMessage { Text(errorMessage).foregroundStyle(.red) }
            }
            .navigationTitle("확인하고 저장").navigationBarTitleDisplayMode(.inline)
            .interactiveDismissDisabled(isSaving)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("취소") { dismiss() }.disabled(isSaving) }
                ToolbarItem(placement: .confirmationAction) {
                    if isSaving { ProgressView() } else { Button("저장") { Task { await save() } }.disabled(isLoading || included == 0 || !location.isValid) }
                }
            }
            .task { await load() }
        }
    }

    private func load() async {
        guard isLoading else { return }
        var loaded: [DraftPhoto] = []
        var museum: Museum?
        switch request.source {
        case .suggestion(let suggestion):
            museum = suggestion.museum
            for photo in suggestion.photos {
                if let asset = AssetLoader.asset(photo.id), let draft = await PhotoImport.draft(from: asset, kind: photo.kind, included: VisitPlanner.isRelevant(photo)) {
                    loaded.append(draft)
                } else { failed += 1 }
            }
        case .picked(let items):
            for item in items { if let draft = await PhotoImport.draft(from: item) { loaded.append(draft) } else { failed += 1 } }
        }
        loaded.sort { ($0.takenAt ?? .distantFuture) < ($1.takenAt ?? .distantFuture) }
        let kinds = await PhotoImport.classify(loaded)
        for index in loaded.indices { loaded[index].kind = kinds[index] }

        // 위치 → 내 장소와 앱에 든 목록 → Apple 지도 순서로 장소를 짐작합니다.
        if museum == nil, let point = loaded.compactMap(\.coordinate).first {
            let mine = ((try? context.fetch(FetchDescriptor<Place>())) ?? []).map(\.museum)
            museum = nearestMuseum(to: point, in: mine + MuseumDirectory.all)
            if museum == nil { museum = try? await PlaceSearch.museums(around: point, radius: 200).first }
        }
        location = LocationChoice(museum: museum, exhibition: exhibition(for: museum, on: loaded.first?.takenAt))
        drafts = loaded
        isLoading = false
    }

    /// 방문한 날에 열리던 전시회가 하나뿐이면 미리 골라 둡니다.
    private func exhibition(for museum: Museum?, on date: Date?) -> Exhibition? {
        guard let museum, let date else { return nil }
        let shows = exhibitions.filter { $0.place?.name == museum.name && $0.place?.city == museum.city }
        return exhibitionIndex(on: date, periods: shows.map { ($0.startDate, $0.endDate) }, timeZoneID: museum.timeZoneID).map { shows[$0] }
    }

    private func save() async {
        isSaving = true
        defer { isSaving = false }
        do {
            let target = location.resolve(in: context)
            try await PhotoImport.save(drafts, place: target.place, exhibition: target.exhibition, in: context)
            await scanner.finishReview(excluded: drafts.filter { !$0.isIncluded }.compactMap(\.assetID))
            dismiss()
        } catch {
            errorMessage = "저장하지 못했어요. 저장 공간을 확인하고 다시 시도해 주세요."
        }
    }
}

private struct DraftRow: View {
    @Binding var draft: DraftPhoto
    let timeZoneID: String?
    var body: some View {
        HStack(spacing: 12) {
            SquarePreview(data: draft.preview).frame(width: 76).opacity(draft.isIncluded ? 1 : 0.35)
            VStack(alignment: .leading, spacing: 8) {
                Toggle(isOn: $draft.isIncluded) {
                    Text(DateText.dayTime(draft.takenAt, timeZoneID: timeZoneID)).font(.caption).foregroundStyle(.secondary)
                }
                Picker("종류", selection: $draft.kind) { ForEach(PhotoKind.allCases) { Text($0.name).tag($0) } }
                    .pickerStyle(.segmented).disabled(!draft.isIncluded)
            }
        }
    }
}

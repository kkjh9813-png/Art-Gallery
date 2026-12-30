// 저장 전 확인: 장소별로 나뉜 묶음을 살펴보고 한 번에 저장합니다.
import GalleryCore
import PhotosUI
import SwiftData
import SwiftUI

struct ReviewRequest: Identifiable {
    enum Source { case suggestions([VisitSuggestion]), picked([PhotosPickerItem]), ready([DraftPhoto]), prepared([DraftGroup]) }
    let id = UUID()
    let source: Source
}

struct DraftReviewView: View {
    let request: ReviewRequest
    @Environment(LibraryScanner.self) private var scanner
    @Environment(ArtworkWriter.self) private var writer
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var groups: [DraftGroup] = []
    @State private var step: (text: String, done: Int, total: Int)? = ("사진을 준비하고 있어요", 0, 0)
    @State private var isSaving = false
    @State private var failed = 0
    @State private var errorMessage: String?
    /// 어떤 작품인지 고르고 있는 사진
    @State private var finding: DraftPhoto?
    @State private var startWork: CatalogWork?
    @State private var isSelecting = false
    @State private var selected: Set<UUID> = []

    private var included: Int { groups.map(\.included).reduce(0, +) }
    private var unsure: Int { groups.flatMap(\.drafts).filter { $0.needsCheck && $0.isIncluded }.count }
    private var canSave: Bool { step == nil && included > 0 && groups.allSatisfy { $0.included == 0 || $0.location.isValid } }

    var body: some View {
        NavigationStack {
            Group {
                if let step { WorkingView(text: step.text, done: step.done, total: step.total) } else { form }
            }
            .navigationTitle("확인하고 저장").navigationBarTitleDisplayMode(.inline)
            .interactiveDismissDisabled(isSaving)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("취소") { dismiss() }.disabled(isSaving) }
                ToolbarItem(placement: .confirmationAction) { Button("모두 저장") { Task { await save() } }.disabled(!canSave) }
                if step == nil, groups.flatMap(\.drafts).count > 1 {
                    ToolbarItem(placement: .topBarTrailing) { Button(isSelecting ? "고르기 끝" : "여러 장") { isSelecting.toggle(); selected = [] } }
                }
            }
            .safeAreaInset(edge: .bottom) { if isSelecting, step == nil { moveBar } }
            .sheet(item: $finding) { photo in
                WorkFinderView(preview: photo.preview, near: group(of: photo.id)?.location.museum?.coordinate, candidates: photo.candidates, currentID: photo.chosen?.id ?? "", start: startWork) { work in
                    change(photo.id) { $0.chosen = work; $0.isConfirmed = true; if !$0.candidates.contains(where: { $0.id == work.id }) { $0.candidates.insert(work, at: 0) } }
                } onClear: { change(photo.id) { $0.chosen = nil; $0.isConfirmed = false } }
            }
            .task { await load() }
        }
    }

    private var form: some View {
        Form {
            Section {
                Text(groups.count > 1 ? "사진 \(included)장을 장소와 날짜, 전시회에 따라 \(groups.count)묶음으로 나눴어요. 확인하고 한 번에 저장하세요." : "사진 \(included)장을 확인해 주세요.")
                if unsure > 0 { Label("\(unsure)장은 상설인지 특별전인지 확실하지 않아요. 주황색 표시를 확인해 주세요.", systemImage: "questionmark.circle").foregroundStyle(.orange) }
                if failed > 0 { Text("\(failed)장은 읽지 못해 뺐어요.").foregroundStyle(.secondary) }
                if let errorMessage { Text(errorMessage).foregroundStyle(.red) }
            }
            ForEach($groups) { $group in
                let number = (groups.firstIndex { $0.id == group.id } ?? 0) + 1
                LocationSection(choice: $group.location, near: group.drafts.compactMap(\.coordinate).first,
                                date: group.drafts.compactMap(\.takenAt).first,
                                header: groups.count > 1 ? "\(number)번째 묶음 · \(group.location.museum == nil ? "" : group.kindName + " · ")\(DateText.day(group.drafts.compactMap(\.takenAt).first, timeZoneID: group.location.museum?.timeZoneID))" : "어디서 보았나요?")
                Section {
                    ForEach($group.drafts) { $draft in
                        HStack(spacing: 10) {
                            if isSelecting {
                                Button { if selected.remove(draft.id) == nil { selected.insert(draft.id) } } label: {
                                    Image(systemName: selected.contains(draft.id) ? "checkmark.circle.fill" : "circle").font(.title3).frame(width: 32, height: 60)
                                }
                                .buttonStyle(.borderless).accessibilityLabel(selected.contains(draft.id) ? "고름" : "고르기")
                            }
                            DraftRow(draft: $draft, timeZoneID: group.location.museum?.timeZoneID, onFind: { startWork = nil; finding = draft }, onOpen: { startWork = $0; finding = draft }) { moveMenu(draft.id, in: group) }
                        }
                    }
                    if number > 1 { Button("위 묶음과 합치기", systemImage: "arrow.up.to.line") { DraftGroups.mergeWithPrevious(&groups, group.id) } }
                } footer: { if number == groups.count { Text("명판과 추가 컷은 바로 앞 작품과 한 묶음이 됩니다. 명판의 글은 저장할 때 읽습니다.") } }
            }
        }
    }

    @ViewBuilder private func moveMenu(_ photo: UUID, in group: DraftGroup) -> some View {
        Menu {
            if group.drafts.first?.id != photo { Button("여기부터 새 묶음으로 나누기", systemImage: "scissors") { DraftGroups.split(&groups, at: photo) } }
            if group.drafts.count > 1 { Button("이 사진만 새 묶음으로", systemImage: "plus.square") { DraftGroups.move(&groups, photo: photo, to: nil) } }
            ForEach(groups.filter { $0.id != group.id }) { other in
                Button("옮기기: \(other.title)") { DraftGroups.move(&groups, photo: photo, to: other.id) }
            }
        } label: { Image(systemName: "folder").frame(width: 36, height: 36) }
        .accessibilityLabel("묶음 바꾸기")
    }

    /// 고른 사진을 한꺼번에 옮기는 아래쪽 막대
    private var moveBar: some View {
        HStack {
            Text(selected.isEmpty ? "옮길 사진을 골라 주세요" : "\(selected.count)장 고름").font(.subheadline)
            Spacer()
            Menu("옮기기") {
                ForEach(groups) { group in Button(group.title) { moveSelected(to: group.id) } }
                Button("새 묶음으로", systemImage: "plus.square") { moveSelected(to: nil) }
            }
            .buttonStyle(.borderedProminent).disabled(selected.isEmpty)
        }
        .padding().background(.bar)
    }

    private func moveSelected(to group: UUID?) {
        DraftGroups.move(&groups, photos: selected, to: group)
        selected = []
        isSelecting = false
    }

    private func group(of photo: UUID) -> DraftGroup? { groups.first { $0.drafts.contains { $0.id == photo } } }

    private func change(_ photo: UUID, _ edit: (inout DraftPhoto) -> Void) {
        guard let g = groups.firstIndex(where: { $0.drafts.contains { $0.id == photo } }), let p = groups[g].drafts.firstIndex(where: { $0.id == photo }) else { return }
        edit(&groups[g].drafts[p])
    }

    private func load() async {
        guard groups.isEmpty else { return }
        let loader = DraftLoader { text, done, total in step = (text, done, total) }
        guard let made = await loader.load(request.source, in: context), !Task.isCancelled else { return }
        failed = loader.failed
        groups = made
        step = nil
    }

    private func save() async {
        isSaving = true
        defer { isSaving = false; step = nil }
        var left = groups
        let result = await DraftSaving.save(&left, progress: { step = ("작품을 저장하고 명판을 읽고 있어요", $0, $1) }) { group in
            let target = group.location.resolve(in: context)
            return try await PhotoImport.save(group.drafts, place: target.place, exhibition: target.exhibition, in: context)
        }
        await scanner.finishReview(excluded: result.excluded)
        writer.enqueue(result.artworks) // 설명은 저장한 뒤 뒤에서 이어서 씁니다.
        if result.isComplete { return dismiss() }
        groups = left
        errorMessage = (result.artworks.isEmpty ? "" : "작품 \(result.artworks.count)점은 저장했어요. ") + "아래 사진은 저장하지 못했어요. 저장 공간을 확인하고 다시 눌러 주세요."
    }
}

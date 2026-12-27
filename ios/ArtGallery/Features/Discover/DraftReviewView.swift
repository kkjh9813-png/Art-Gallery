// 저장 전 확인: 장소별로 나뉜 묶음을 살펴보고 한 번에 저장합니다.
import GalleryCore
import PhotosUI
import SwiftData
import SwiftUI

struct ReviewRequest: Identifiable {
    enum Source { case suggestions([VisitSuggestion]), picked([PhotosPickerItem]), ready([DraftPhoto]) }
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

    private var included: Int { groups.map(\.included).reduce(0, +) }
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
            }
            .task { await load() }
        }
    }

    private var form: some View {
        Form {
            Section {
                Text(groups.count > 1 ? "사진 \(included)장을 장소와 날짜에 따라 \(groups.count)묶음으로 나눴어요. 확인하고 한 번에 저장하세요." : "사진 \(included)장을 확인해 주세요.")
                if failed > 0 { Text("\(failed)장은 읽지 못해 뺐어요.").foregroundStyle(.secondary) }
                if let errorMessage { Text(errorMessage).foregroundStyle(.red) }
            }
            ForEach($groups) { $group in
                let number = (groups.firstIndex { $0.id == group.id } ?? 0) + 1
                LocationSection(choice: $group.location, near: group.drafts.compactMap(\.coordinate).first,
                                header: groups.count > 1 ? "\(number)번째 묶음 · \(DateText.day(group.drafts.compactMap(\.takenAt).first, timeZoneID: group.location.museum?.timeZoneID))" : "어디서 보았나요?")
                Section {
                    ForEach($group.drafts) { $draft in
                        DraftRow(draft: $draft, timeZoneID: group.location.museum?.timeZoneID) { moveMenu(draft.id, in: group) }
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

    private func load() async {
        guard groups.isEmpty else { return }
        var loaded: [DraftPhoto] = []
        switch request.source {
        case .ready(let drafts):
            loaded = drafts
            if drafts.isEmpty { step = ("어떤 작품인지 찾아보고 있어요", 2, 8); return }
        case .suggestions(let suggestions):
            let photos = suggestions.flatMap(\.photos)
            for (index, photo) in photos.enumerated() {
                step = ("사진을 읽고 있어요", index, photos.count)
                if let asset = AssetLoader.asset(photo.id), let draft = await PhotoImport.draft(from: asset, kind: photo.kind, included: VisitPlanner.isRelevant(photo)) {
                    loaded.append(draft)
                } else { failed += 1 }
            }
        case .picked(let items):
            for (index, item) in items.enumerated() {
                step = ("사진을 읽고 있어요", index, items.count)
                if let draft = await PhotoImport.draft(from: item) { loaded.append(draft) } else { failed += 1 }
            }
        }
        loaded.sort { ($0.takenAt ?? .distantFuture) < ($1.takenAt ?? .distantFuture) }

        step = ("작품과 명판을 구분하고 있어요", 0, 0)
        let kinds = await PhotoImport.classify(loaded)
        for index in loaded.indices { loaded[index].kind = kinds[index] }

        step = ("어디서 찍었는지 정리하고 있어요", 0, 0)
        var made = DraftGroups.make(loaded, in: context)
        if ArtworkCatalog.isOn {
            for g in made.indices {
                let name = ArtworkCatalog.publicMuseum(near: made[g].location.museum?.coordinate)?.name ?? "이름난"
                step = ("\(name) 작품 목록을 받고 있어요", 0, 0)
                await ArtworkCatalog.shared.prepare(near: made[g].location.museum?.coordinate) { done, total in
                    step = ("\(name) 작품과 비교할 그림을 받고 있어요\n처음 한 번만 받으면 됩니다", done, total)
                }
                let arts = made[g].drafts.indices.filter { made[g].drafts[$0].kind == .art && made[g].drafts[$0].isIncluded }
                for (count, index) in arts.enumerated() {
                    step = ("어떤 작품인지 찾아보고 있어요", count, arts.count)
                    let found = await ArtworkCatalog.shared.identify(made[g].drafts[index].preview)
                    made[g].drafts[index].candidates = found.candidates
                    made[g].drafts[index].chosen = found.best
                }
            }
        }
        guard !Task.isCancelled else { return }
        groups = made
        step = nil
    }

    private func save() async {
        isSaving = true
        defer { isSaving = false; step = nil }
        do {
            var saved: [Artwork] = []
            for (index, group) in groups.enumerated() where group.included > 0 {
                step = ("작품을 저장하고 명판을 읽고 있어요", index, groups.count)
                let target = group.location.resolve(in: context)
                saved += try await PhotoImport.save(group.drafts, place: target.place, exhibition: target.exhibition, in: context)
            }
            await scanner.finishReview(excluded: groups.flatMap(\.drafts).filter { !$0.isIncluded }.compactMap(\.assetID))
            writer.enqueue(saved) // 설명은 저장한 뒤 뒤에서 이어서 씁니다.
            dismiss()
        } catch {
            errorMessage = "저장하지 못한 사진이 있어요. 저장 공간을 확인하고 다시 시도해 주세요."
        }
    }
}

/// 기다리는 동안 보여 주는 화면. 글이 한 줄로 가운데에 자연스럽게 나옵니다.
struct WorkingView: View {
    let text: String
    let done: Int
    let total: Int
    var body: some View {
        VStack(spacing: 18) {
            Image(systemName: "photo.artframe").font(.system(size: 44)).foregroundStyle(Theme.accent).symbolEffect(.pulse)
            Text(text).font(.headline).multilineTextAlignment(.center).contentTransition(.opacity)
            if total > 1 {
                ProgressView(value: Double(done), total: Double(total)).frame(maxWidth: 220)
                Text("\(min(done + 1, total)) / \(total)").font(.subheadline).foregroundStyle(.secondary).monospacedDigit()
            } else {
                ProgressView()
            }
        }
        .padding(32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .animation(.easeInOut, value: text)
    }
}

private struct DraftRow<Move: View>: View {
    @Binding var draft: DraftPhoto
    let timeZoneID: String?
    @ViewBuilder let move: Move

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                SquarePreview(data: draft.preview).frame(width: 76).opacity(draft.isIncluded ? 1 : 0.35)
                VStack(alignment: .leading, spacing: 4) {
                    if draft.kind == .art { workMenu }
                    Text(DateText.dayTime(draft.takenAt, timeZoneID: timeZoneID)).font(.caption).foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Toggle("넣기", isOn: $draft.isIncluded).labelsHidden()
            }
            HStack {
                Picker("종류", selection: $draft.kind) { ForEach(PhotoKind.allCases) { Text($0.name).tag($0) } }
                    .pickerStyle(.segmented).disabled(!draft.isIncluded)
                move
            }
        }
        .buttonStyle(.borderless)
    }

    /// 도감에서 찾은 작품. 틀리면 다른 후보를 고르거나 비웁니다.
    @ViewBuilder private var workMenu: some View {
        if draft.candidates.isEmpty {
            Text("작품 제목은 명판에서 읽어요").font(.caption).foregroundStyle(.secondary)
        } else {
            Menu {
                ForEach(draft.candidates) { work in Button { draft.chosen = work } label: { Text(work.title); Text(work.caption) } }
                Button("여기에 없어요") { draft.chosen = nil }
            } label: {
                VStack(alignment: .leading, spacing: 1) {
                    Text(draft.chosen?.title ?? "비슷한 작품 \(draft.candidates.count)개 보기").font(.subheadline.bold())
                    if let chosen = draft.chosen, !chosen.caption.isEmpty { Text(chosen.caption).font(.caption) }
                }
                .multilineTextAlignment(.leading).lineLimit(2)
            }
        }
    }
}

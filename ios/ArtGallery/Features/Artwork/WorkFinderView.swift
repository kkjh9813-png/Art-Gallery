// 어떤 작품인지 고르기: 비슷한 그림 보기, 더 넓게 찾기, 이름으로 찾기. 누르면 바로 정하지 않고 확인 화면을 먼저 보여 줍니다.
import GalleryCore
import SwiftUI

struct WorkFinderView: View {
    let preview: Data?
    let near: Coordinate?
    /// 지금 골라 둔 작품의 번호
    var currentID = ""
    /// 바로 확인 화면을 열 작품
    var start: CatalogWork?
    let onChoose: (CatalogWork) -> Void
    var onClear: (() -> Void)?
    @Environment(\.dismiss) private var dismiss
    @State private var candidates: [CatalogWork]
    @State private var results: [CatalogWork] = []
    @State private var path: [CatalogWork] = []
    @State private var query = ""
    @State private var step: String?
    @State private var message: String?
    @State private var searchMessage: String?
    @State private var isSearching = false
    @State private var isWide = false

    init(preview: Data?, near: Coordinate?, candidates: [CatalogWork], currentID: String = "", query: String = "", start: CatalogWork? = nil, onChoose: @escaping (CatalogWork) -> Void, onClear: (() -> Void)? = nil) {
        self.preview = preview
        self.near = near
        self.currentID = currentID
        self.start = start
        self.onChoose = onChoose
        self.onClear = onClear
        _candidates = State(initialValue: candidates)
        _query = State(initialValue: query)
    }

    var body: some View {
        NavigationStack(path: $path) {
            List {
                Section {
                    PreviewImage(data: preview).scaledToFit().frame(maxWidth: .infinity, maxHeight: 180).listRowBackground(Color.clear)
                }
                Section("사진과 비슷한 작품") {
                    ForEach(candidates) { WorkRow(work: $0, isCurrent: $0.id == currentID) }
                    if let step { HStack(spacing: 10) { ProgressView(); Text(step) }.foregroundStyle(.secondary) }
                    if let message, step == nil { Text(message).font(.subheadline).foregroundStyle(.secondary) }
                    if preview != nil, step == nil, !isWide {
                        Button("더 넓게 찾아보기", systemImage: "magnifyingglass") { Task { await compare(wide: true) } }
                    }
                }
                Section {
                    HStack {
                        TextField("예: 르누아르 그네", text: $query).submitLabel(.search).onSubmit { Task { await search() } }
                        if isSearching { ProgressView() } else { Button("찾기") { Task { await search() } }.disabled(query.trimmingCharacters(in: .whitespaces).isEmpty) }
                    }
                    ForEach(results) { WorkRow(work: $0, isCurrent: $0.id == currentID) }
                    if let searchMessage { Text(searchMessage).font(.subheadline).foregroundStyle(.secondary) }
                } header: { Text("제목이나 작가로 찾기") } footer: { Text("적은 검색어만 위키데이터로 보냅니다. 사진은 보내지 않아요.") }
                if let onClear {
                    Section { Button("이 작품이 아니에요 (작품 정보 비우기)", role: .destructive) { onClear(); dismiss() } }
                }
            }
            .buttonStyle(.borderless)
            .navigationTitle("어떤 작품인가요?").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("닫기") { dismiss() } } }
            .navigationDestination(for: CatalogWork.self) { work in
                WorkConfirmView(work: work, preview: preview, isCurrent: work.id == currentID) { onChoose(work); dismiss() }
            }
            .task {
                if let start, path.isEmpty { path = [start] }
                if candidates.isEmpty { guard await compare(wide: false) else { return } }
                // 닮은 그림이 하나도 없으면 묻지 않고 덜 알려진 작품까지 넓혀 봅니다.
                if start == nil, candidates.allSatisfy(\.isDistant), !Task.isCancelled { await compare(wide: true) }
            }
        }
    }

    /// 비교를 끝까지 했으면 true
    @discardableResult
    private func compare(wide: Bool) async -> Bool {
        guard let preview, step == nil else { return false }
        guard ArtworkCatalog.isOn else { message = "설정에서 「작품 정보 자동으로 찾기」를 켜면 비슷한 작품을 찾아 드려요."; return false }
        step = "비교할 그림을 준비하고 있어요"
        defer { step = nil }
        await ArtworkCatalog.shared.prepare(near: near, isWide: wide) { done, total in step = "비교할 그림을 받고 있어요 (\(done)/\(total))" }
        step = "비슷한 그림을 찾고 있어요"
        let found = await ArtworkCatalog.shared.identify(preview)
        guard !Task.isCancelled else { return false }
        isWide = wide
        if !found.candidates.isEmpty { candidates = found.candidates }
        message = found.isMissingDetails ? "비슷한 그림은 있는데 작품 정보를 받지 못했어요. 잠시 뒤 다시 해 주세요."
            : candidates.isEmpty ? "비슷한 작품을 찾지 못했어요. " + (wide ? "아래에서 작가나 제목으로 찾아보세요." : "더 넓게 찾아보거나 아래에서 작가나 제목으로 찾아보세요.") : nil
        if found.isMissingDetails { isWide = false }
        return !found.isMissingDetails
    }

    private func search() async {
        guard !isSearching, !query.trimmingCharacters(in: .whitespaces).isEmpty else { return }
        isSearching = true
        defer { isSearching = false }
        do {
            results = try await ArtworkCatalog.shared.search(query)
            searchMessage = results.isEmpty ? "찾지 못했어요. 작가 이름만 적거나 영어·원어로 적어 보세요." : nil
        } catch { searchMessage = "지금은 찾을 수 없어요. 인터넷을 확인하고 잠시 뒤 다시 해 주세요." }
    }
}

private struct WorkRow: View {
    let work: CatalogWork
    let isCurrent: Bool
    var body: some View {
        NavigationLink(value: work) {
            HStack(spacing: 12) {
                WorkPicture(work: work, isLarge: false).frame(width: 64, height: 64).clipped()
                VStack(alignment: .leading, spacing: 2) {
                    Text(work.fullTitle).font(.subheadline.bold())
                    if !work.caption.isEmpty { Text(work.caption).font(.caption).foregroundStyle(.secondary) }
                    WorkHint(work: work)
                    if isCurrent { Text("지금 고른 작품").font(.caption.bold()).foregroundStyle(Theme.accent) }
                }
            }
        }
    }
}

/// 얼마나 닮았는지 알려 주는 한 줄
struct WorkHint: View {
    let work: CatalogWork
    var body: some View {
        if work.isDistant { Text("조금 비슷한 그림").font(.caption).foregroundStyle(.secondary) } else if work.isPart { Text("이 그림의 일부를 찍은 사진 같아요").font(.caption).foregroundStyle(.secondary) }
    }
}

/// 비슷한 그림을 옆으로 늘어놓습니다. 누르면 확인 화면을 엽니다.
struct WorkStrip: View {
    let works: [CatalogWork]
    let onOpen: (CatalogWork) -> Void
    var body: some View {
        ScrollView(.horizontal) {
            HStack(alignment: .top, spacing: 10) {
                ForEach(works) { work in
                    Button { onOpen(work) } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            WorkPicture(work: work, isLarge: false).frame(width: 84, height: 84).clipped()
                            Text(work.title).font(.caption).lineLimit(2).multilineTextAlignment(.leading)
                        }
                        .frame(width: 84, alignment: .leading)
                    }
                    .accessibilityLabel("\(work.title) 확인하기")
                }
            }
        }
        .scrollIndicators(.hidden)
    }
}

/// 위키미디어 공용의 작품 그림
struct WorkPicture: View {
    let work: CatalogWork
    let isLarge: Bool
    @State private var data: Data?
    @State private var isLoading = true

    var body: some View {
        Group {
            if let data { PreviewImage(data: data).scaledToFit() } else {
                Rectangle().fill(.quaternary).overlay { if isLoading { ProgressView() } else { Image(systemName: "photo").foregroundStyle(.secondary) } }
                    .aspectRatio(isLarge ? 1.3 : 1, contentMode: .fit)
            }
        }
        .accessibilityLabel(work.title)
        .task(id: work.id) {
            data = await ArtworkCatalog.shared.picture(of: work, isLarge: isLarge)
            isLoading = false
        }
    }
}

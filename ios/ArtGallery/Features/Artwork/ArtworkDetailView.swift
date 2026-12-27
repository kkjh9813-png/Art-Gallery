// 작품 상세: 사진, 기본 정보, 설명, 감상 포인트, 특징, 배경, 명판, 메모
import GalleryCore
import Photos
import SwiftData
import SwiftUI

struct ArtworkDetailView: View {
    @Bindable var artwork: Artwork
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var selected: UUID?
    @State private var sheet: Sheet?
    @State private var isDeleting = false
    @State private var isWriting = false
    @State private var message: String?

    private enum Sheet: String, Identifiable { case edit, wiki, zoom, photo; var id: String { rawValue } }
    private var current: ArtPhoto? { artwork.sortedPhotos.first { $0.uuid == selected } ?? artwork.cover }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                photos
                facts
                stories
                section("내 메모") {
                    TextField("그날의 느낌을 적어 보세요", text: $artwork.note, axis: .vertical).textFieldStyle(.roundedBorder).lineLimit(3...)
                }
            }
            .padding()
        }
        .scrollDismissesKeyboard(.interactively)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                FavoriteButton(isOn: $artwork.isFavorite)
                Menu {
                    Button("정보 수정", systemImage: "pencil") { sheet = .edit }
                    Button("위키백과에서 배경 찾기", systemImage: "book") { sheet = .wiki }
                    if current?.kind == .label { Button("명판 다시 읽기", systemImage: "text.viewfinder") { Task { await readLabels() } } }
                    if current != nil { Button("이 사진 관리", systemImage: "photo") { sheet = .photo } }
                    Button("작품 삭제", systemImage: "trash", role: .destructive) { isDeleting = true }
                } label: { Image(systemName: "ellipsis.circle") }
                .accessibilityLabel("더 보기")
            }
        }
        .sheet(item: $sheet) { sheet in
            switch sheet {
            case .edit: ArtworkEditView(artwork: artwork)
            case .wiki: WikipediaView(artwork: artwork)
            case .zoom: if let current { ZoomView(photo: current) }
            case .photo: if let current { PhotoManageView(photo: current) }
            }
        }
        .confirmationDialog("이 작품을 갤러리에서 지울까요?", isPresented: $isDeleting, titleVisibility: .visible) {
            Button("삭제", role: .destructive) { context.delete(artwork); try? context.save(); dismiss() }
        } message: { Text("설명과 메모가 지워집니다. 사진 보관함의 원본은 그대로 남습니다.") }
        .alert(message ?? "", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) { Button("확인") {} }
        .onDisappear { try? context.save() }
    }

    @ViewBuilder private var photos: some View {
        if let current {
            VStack(alignment: .leading, spacing: 8) {
                Button { sheet = .zoom } label: {
                    PreviewImage(data: current.preview).scaledToFit().frame(maxWidth: .infinity, maxHeight: 460)
                }
                .buttonStyle(.plain).accessibilityLabel("사진 크게 보기")
                if artwork.sortedPhotos.count > 1 {
                    ScrollView(.horizontal) {
                        HStack {
                            ForEach(artwork.sortedPhotos) { photo in
                                Button { selected = photo.uuid } label: {
                                    VStack(spacing: 2) {
                                        SquarePreview(data: photo.preview).frame(width: 64)
                                            .border(photo.uuid == current.uuid ? Theme.accent : .clear, width: 3)
                                        Text(photo.kind.name).font(.caption2)
                                    }
                                }
                                .buttonStyle(.plain).accessibilityAddTraits(photo.uuid == current.uuid ? .isSelected : [])
                            }
                        }
                    }
                }
                Text(DateText.dayTime(current.takenAt, timeZoneID: artwork.place?.timeZoneID)).font(.caption).foregroundStyle(.secondary)
            }
        } else {
            Text("사진이 없습니다.").foregroundStyle(.secondary)
        }
    }

    private var facts: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(artwork.displayTitle).font(.title2.bold()).textSelection(.enabled)
                if !artwork.artist.isEmpty { Text(artwork.artist) }
            }
            Divider()
            Grid(alignment: .topLeading, horizontalSpacing: 16, verticalSpacing: 6) {
                row("연도", artwork.year)
                row("재료", artwork.medium)
                row("사조", artwork.period)
                row("찍은 때", DateText.dayTime(artwork.takenAt, timeZoneID: artwork.place?.timeZoneID))
                if let show = artwork.exhibition {
                    GridRow { Text("전시회").foregroundStyle(.secondary); NavigationLink(value: Route.exhibition(show)) { Text([show.title, show.period].filter { !$0.isEmpty }.joined(separator: "\n")).multilineTextAlignment(.leading) } }
                }
                GridRow {
                    Text("장소").foregroundStyle(.secondary)
                    if let place = artwork.place {
                        NavigationLink(value: Route.place(place)) { Text([place.name, place.cityLine].filter { !$0.isEmpty }.joined(separator: ", ")) }
                    } else {
                        Button("장소 정하기") { sheet = .edit }
                    }
                }
            }
            .font(.subheadline).multilineTextAlignment(.leading)
        }
        .padding().frame(maxWidth: .infinity, alignment: .leading)
        .background(.background.secondary, in: .rect(cornerRadius: 4))
    }

    @ViewBuilder private func row(_ name: String, _ value: String) -> some View {
        if !value.isEmpty { GridRow { Text(name).foregroundStyle(.secondary); Text(value).textSelection(.enabled) } }
    }

    @ViewBuilder private var stories: some View {
        if OnDeviceWriter.isAvailable, !artwork.labelText.isEmpty || !artwork.background.isEmpty {
            Button { Task { await write() } } label: {
                if isWriting { ProgressView() } else { Label("기기 안의 AI로 설명 쓰기", systemImage: "sparkles") }
            }
            .buttonStyle(.bordered).disabled(isWriting)
        }
        if !artwork.about.isEmpty {
            section("작품 설명") {
                Text(artwork.about)
                if artwork.isAIWritten { Text("기기 안의 AI가 명판과 위키백과 글을 바탕으로 썼습니다. 틀릴 수 있어요.").font(.caption).foregroundStyle(.secondary) }
            }
        }
        section("이렇게 보세요") {
            points(artwork.lookFor.isEmpty ? ViewingGuide.tips(medium: artwork.medium, period: artwork.period) : artwork.lookFor)
        }
        if !artwork.features.isEmpty { section("특징") { points(artwork.features) } }
        section("배경 이야기") {
            if artwork.background.isEmpty {
                Button("위키백과에서 찾기", systemImage: "book") { sheet = .wiki }
            } else {
                Text(artwork.background).textSelection(.enabled)
                if let url = URL(string: artwork.backgroundSource), url.scheme == "https" { Link("출처: 위키백과 (CC BY-SA)", destination: url).font(.caption) }
            }
        }
        if !artwork.labelText.isEmpty { section("명판에 적힌 글") { Text(artwork.labelText).font(.callout).textSelection(.enabled) } }
    }

    private func section(_ title: String, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 8) { Text(title).font(.headline); content() }.frame(maxWidth: .infinity, alignment: .leading)
    }

    private func points(_ items: [String]) -> some View {
        ForEach(items, id: \.self) { item in
            HStack(alignment: .top, spacing: 10) { Rectangle().fill(Theme.accent).frame(width: 3); Text(item) }.fixedSize(horizontal: false, vertical: true)
        }
    }

    private func readLabels() async {
        var texts: [String] = []
        for photo in artwork.sortedPhotos where photo.kind == .label { if let data = photo.preview { texts.append(await PhotoImport.readLabel(data)) } }
        let text = texts.filter { !$0.isEmpty }.joined(separator: "\n\n")
        guard !text.isEmpty else { message = "명판에서 글을 찾지 못했어요."; return }
        artwork.labelText = text
        artwork.fillEmpty(from: LabelParser.parse(texts.first ?? ""))
    }

    private func write() async {
        isWriting = true
        defer { isWriting = false }
        do {
            guard let guide = try await OnDeviceWriter.write(title: artwork.title, artist: artwork.artist, label: artwork.labelText, background: artwork.background) else { return }
            // 직접 쓴 글은 그대로 두고, 비어 있거나 전에 AI가 쓴 글만 바꿉니다.
            if artwork.about.isEmpty || artwork.isAIWritten { artwork.about = guide.about; artwork.isAIWritten = true }
            if artwork.features.isEmpty || artwork.isAIWritten { artwork.features = guide.features }
            if artwork.lookFor.isEmpty || artwork.isAIWritten { artwork.lookFor = guide.lookFor }
        } catch {
            message = "설명을 쓰지 못했어요. 잠시 후 다시 시도해 주세요."
        }
    }
}

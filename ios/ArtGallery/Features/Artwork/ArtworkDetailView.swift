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
    @State private var startWork: CatalogWork?
    @State private var deleting: DeleteRequest?
    @State private var deletesArtwork = false
    @Environment(ArtworkWriter.self) private var writer
    @Environment(LibraryScanner.self) private var scanner
    private var isWriting: Bool { writer.current == artwork.uuid }
    @State private var message: String?

    private enum Sheet: String, Identifiable { case edit, wiki, zoom, photo, finder; var id: String { rawValue } }
    private var current: ArtPhoto? { artwork.sortedPhotos.first { $0.uuid == selected } ?? artwork.cover }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                photos
                WholePictureView(artwork: artwork)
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
                    Button("작품 확인·바꾸기", systemImage: "photo.artframe") { openFinder() }
                    Button("정보 수정", systemImage: "pencil") { sheet = .edit }
                    Button("위키백과에서 배경 찾기", systemImage: "book") { sheet = .wiki }
                    if current?.kind == .label { Button("명판 다시 읽기", systemImage: "text.viewfinder") { Task { await readLabels() } } }
                    if current != nil { Button("이 사진 관리", systemImage: "photo") { sheet = .photo } }
                    Button("작품 삭제", systemImage: "trash", role: .destructive) { deleting = DeleteRequest(title: "이 작품을", artworks: [artwork]) }
                } label: { Image(systemName: "ellipsis.circle") }
                .accessibilityLabel("더 보기")
            }
        }
        .sheet(item: $sheet, onDismiss: { if deletesArtwork { deleteArtwork() } }) { sheet in
            switch sheet {
            case .edit: ArtworkEditView(artwork: artwork)
            case .wiki: WikipediaView(artwork: artwork)
            case .zoom: if let current { ZoomView(photo: current) }
            case .finder:
                WorkFinderView(preview: artwork.cover?.preview, near: artwork.place?.coordinate, candidates: writer.guesses[artwork.uuid] ?? [], currentID: artwork.catalogID,
                               query: artwork.catalogID.isEmpty ? artwork.artist : "", start: startWork) { writer.choose($0, for: artwork) } onClear: { artwork.forgetWork(); try? context.save() }
            case .photo: if let current { PhotoManageView(photo: current) { deletesArtwork = true } }
            }
        }
        .task { await writer.suggest(for: artwork) }
        .deleteRecords($deleting) { dismiss() }
        .alert(message ?? "", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) { Button("확인") {} }
        .onDisappear { try? context.save() }
    }

    @ViewBuilder private var photos: some View {
        if let current {
            VStack(alignment: .leading, spacing: 8) {
                Button { sheet = .zoom } label: {
                    PreviewImage(data: current.preview).scaledToFit()
                        .overlay(alignment: .bottomLeading) { ExhibitionCaption(exhibition: artwork.exhibition).padding(8) }
                        .frame(maxWidth: .infinity, maxHeight: 460)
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
                if !artwork.artist.isEmpty {
                    NavigationLink(value: Route.artist(artwork.artist)) { HStack(spacing: 4) { Text(artwork.artistName).multilineTextAlignment(.leading); Image(systemName: "chevron.right").font(.caption) } }
                }
                Button(artwork.catalogID.isEmpty ? "작품 찾기" : "작품 확인·바꾸기") { openFinder() }.font(.subheadline).padding(.top, 4)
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
        if isWriting {
            HStack(spacing: 10) { ProgressView(); Text("작품을 살펴보고 설명을 쓰고 있어요") }.foregroundStyle(.secondary)
        } else if artwork.catalogID.isEmpty || artwork.parts.isEmpty || OnDeviceWriter.isAvailable {
            Button { writer.enqueue([artwork], identify: true) } label: {
                Label(artwork.title.isEmpty ? "어떤 작품인지 알아보기" : "설명 다시 쓰기", systemImage: "sparkles")
            }
            .buttonStyle(.bordered)
        }
        if !isWriting, writer.offline.contains(artwork.uuid) { Text("작품 정보를 받지 못했어요. 인터넷을 확인하고 잠시 뒤 다시 해 주세요.").font(.subheadline).foregroundStyle(.secondary) }
        if artwork.catalogID.isEmpty, !isWriting, let guesses = writer.guesses[artwork.uuid], !guesses.isEmpty || artwork.title.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Text(guesses.isEmpty ? "비슷한 작품을 찾지 못했어요. 「작품 찾기」에서 더 넓게 찾거나 작가 이름으로 찾아보세요." : "이 그림이거나 그 일부인가요? 누르면 그림과 설명을 보여 드려요.").font(.subheadline).foregroundStyle(.secondary)
                ForEach(guesses.prefix(4)) { work in
                    Button { startWork = work; sheet = .finder } label: {
                        HStack(spacing: 12) {
                            WorkPicture(work: work, isLarge: false).frame(width: 56, height: 56).clipped()
                            VStack(alignment: .leading) { Text(work.fullTitle).bold(); if !work.caption.isEmpty { Text(work.caption).font(.caption) }; WorkHint(work: work) }
                        }
                        .multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .buttonStyle(.bordered)
                }
                if guesses.count > 4 { Button("비슷한 그림 더 보기") { openFinder() }.font(.subheadline) }
            }
        }
        if !artwork.about.isEmpty {
            section("작품 설명") {
                Text(artwork.about)
                if artwork.isAIWritten { Text("아이폰 안에서 자동으로 쓴 설명입니다. 틀릴 수 있어요.").font(.caption).foregroundStyle(.secondary) }
            }
        }
        if !artwork.parts.isEmpty {
            section("부분별 의미") {
                ForEach(artwork.parts, id: \.self) { line in part(line) }
                if let url = URL(string: artwork.partsSource), url.scheme == "https" { Link("근거: 위키백과 (CC BY-SA)", destination: url).font(.caption) }
                if artwork.parts == artwork.autoParts { Text("자동으로 정리한 내용입니다. 해석은 여러 가지일 수 있어요.").font(.caption).foregroundStyle(.secondary) }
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

    /// "부분: 뜻"에서 부분을 굵게 보여 줍니다.
    private func part(_ line: String) -> some View {
        let pieces = line.split(separator: ":", maxSplits: 1).map { $0.trimmingCharacters(in: .whitespaces) }
        let hasName = pieces.count == 2 && pieces[0].count <= 40
        return VStack(alignment: .leading, spacing: 2) {
            if hasName { Text(pieces[0]).bold() }
            Text(hasName ? pieces[1] : line)
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(.leading, 13).overlay(alignment: .leading) { Rectangle().fill(Theme.accent).frame(width: 3) }
    }

    private func points(_ items: [String]) -> some View {
        ForEach(items, id: \.self) { item in
            HStack(alignment: .top, spacing: 10) { Rectangle().fill(Theme.accent).frame(width: 3); Text(item) }.fixedSize(horizontal: false, vertical: true)
        }
    }

    /// 하나뿐인 사진을 빼면서 작품까지 지우기로 했을 때
    private func deleteArtwork() {
        deletesArtwork = false
        do {
            let photos = try RecordDeletion.delete([artwork], in: context)
            Task { await scanner.forget(photos) }
            dismiss()
        } catch { message = "지우지 못했어요. 저장 공간을 확인하고 다시 해 주세요." }
    }

    private func openFinder() {
        startWork = nil
        sheet = .finder
    }

    private func readLabels() async {
        var texts: [String] = []
        for photo in artwork.sortedPhotos where photo.kind == .label { if let data = photo.preview { texts.append(await PhotoImport.readLabel(data)) } }
        let text = texts.filter { !$0.isEmpty }.joined(separator: "\n\n")
        guard !text.isEmpty else { message = "명판에서 글을 찾지 못했어요."; return }
        artwork.labelText = text
        artwork.fillEmpty(from: LabelParser.parse(texts.first ?? ""))
    }
}

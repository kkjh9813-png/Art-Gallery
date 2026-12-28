// 사진 추가: 자동으로 찾은 방문 제안 + 직접 고르기
import GalleryCore
import PhotosUI
import SwiftData
import SwiftUI

struct DiscoverView: View {
    @Environment(PhotoLibrary.self) private var library
    @Environment(LibraryScanner.self) private var scanner
    @Environment(\.openURL) private var openURL
    @State private var picked: [PhotosPickerItem] = []
    @State private var review: ReviewRequest?
    @State private var isAskingAgain = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    PhotosPicker(selection: $picked, maxSelectionCount: 60, selectionBehavior: .ordered, matching: .images, photoLibrary: .shared()) {
                        Label("사진 직접 고르기", systemImage: "photo.on.rectangle.angled")
                    }
                } footer: { Text("고른 사진만 앱에 전달됩니다. 원본은 사진 보관함에 그대로 있고, 어디에도 올리지 않습니다.") }
                automatic
            }
            .navigationTitle("사진 추가")
            .onChange(of: picked) {
                guard !picked.isEmpty else { return }
                review = ReviewRequest(source: .picked(picked))
                picked = []
            }
            .sheet(item: $review) { DraftReviewView(request: $0) }
            .onAppear { if let drafts = DemoData.reviewDrafts, review == nil { review = ReviewRequest(source: .ready(drafts)) }; if let groups = DemoData.reviewGroups, review == nil { review = ReviewRequest(source: .prepared(groups)) } }
        }
    }

    /// 한 번에 다루기 좋은 만큼(사진 120장 안팎)만 묶습니다.
    private var firstBatch: [VisitSuggestion] {
        var count = 0
        return Array(scanner.suggestions.prefix { suggestion in
            count += suggestion.photos.count
            return count <= 120 || count == suggestion.photos.count
        })
    }

    @ViewBuilder private var automatic: some View {
        switch library.status {
        case .notDetermined:
            Section("자동으로 찾기") {
                Text("촬영 날짜, 위치, 사진 내용을 이 아이폰 안에서만 분석해 미술관 방문을 찾아 드립니다. 다음 화면에서 ‘선택한 사진만’ 허용해도 됩니다.")
                Button("사진 접근 허용하기") { Task { await library.request() } }
            }
        case .denied, .restricted:
            Section("자동으로 찾기") {
                Text("사진 접근이 꺼져 있어 자동으로 찾을 수 없어요. 직접 고르기는 그대로 쓸 수 있습니다.")
                Button("설정에서 허용하기") { if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) } }
            }
        default:
            Section {
                if scanner.isScanning {
                    let progress = scanner.progress
                    ProgressView(value: Double(progress.done), total: Double(max(progress.total, 1))) { Text("새 사진을 살펴보는 중 \(progress.done)/\(progress.total)") }
                    Button("멈추기") { scanner.stop() }
                } else {
                    Button("새 사진 찾아보기", systemImage: "sparkle.magnifyingglass") { scanner.start() }
                    Button("모든 사진 다시 확인하기", systemImage: "arrow.clockwise") { isAskingAgain = true }
                        .confirmationDialog("사진 보관함을 처음부터 다시 볼까요?", isPresented: $isAskingAgain, titleVisibility: .visible) {
                            Button("다시 확인하기") { scanner.start(again: true) }
                            Button("넘긴 방문까지 다시 확인하기") { Task { await scanner.restoreDismissed(); scanner.start(again: true) } }
                        } message: { Text("저장한 작품은 그대로 두고, 아직 저장하지 않은 사진을 다시 찾아요. 사진이 많으면 오래 걸려요.") }
                }
                if library.isLimited { Button("허용한 사진 바꾸기", systemImage: "checklist") { library.manageSelection() } }
            } header: { Text("자동으로 찾기") } footer: {
                VStack(alignment: .leading, spacing: 4) {
                    if library.isLimited { Text("허용한 사진 안에서만 찾습니다.") }
                    if let error = scanner.errorMessage { Text(error) }
                    if !scanner.isScanning && scanner.progress.skipped > 0 { Text("원본이 iCloud에만 있는 등의 이유로 \(scanner.progress.skipped)장은 내용을 보지 못했어요. 다음에 다시 봅니다.") }
                }
            }
            Section("찾은 방문 \(scanner.suggestions.count)개") {
                if scanner.suggestions.isEmpty { Text(scanner.isScanning ? "찾는 중이에요." : "새로 찾은 방문이 없어요.").foregroundStyle(.secondary) }
                if scanner.suggestions.count > 1 {
                    let batch = firstBatch
                    Button(batch.count == scanner.suggestions.count ? "모두 한 번에 등록하기" : "최근 \(batch.count)개 한 번에 등록하기", systemImage: "square.stack.3d.up") {
                        review = ReviewRequest(source: .suggestions(batch))
                    }
                }
                ForEach(scanner.suggestions) { suggestion in
                    VStack(alignment: .leading, spacing: 10) {
                        Button { review = ReviewRequest(source: .suggestions([suggestion])) } label: { SuggestionRow(suggestion: suggestion) }.buttonStyle(.plain)
                        Button("넘기기 (다시 제안하지 않기)") { Task { await scanner.dismiss(suggestion) } }.font(.subheadline).buttonStyle(.borderless)
                    }
                        .swipeActions { Button("넘기기", role: .destructive) { Task { await scanner.dismiss(suggestion) } } }
                }
            }
        }
    }
}

private struct SuggestionRow: View {
    let suggestion: VisitSuggestion
    @State private var images: [UIImage] = []

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(suggestion.museum?.name ?? "전시장을 알 수 없는 방문").font(.headline)
            Text("\(DateText.day(suggestion.date, timeZoneID: suggestion.museum?.timeZoneID)) · 사진 \(suggestion.photos.count)장").font(.caption).foregroundStyle(.secondary)
            HStack(spacing: 6) {
                ForEach(images.indices, id: \.self) { index in
                    Color.clear.frame(width: 64, height: 64).overlay { Image(uiImage: images[index]).resizable().scaledToFill() }.clipped()
                }
            }
            .frame(minHeight: 64)
        }
        .contentShape(.rect)
        .task(id: suggestion.id) {
            var loaded: [UIImage] = []
            for photo in suggestion.photos.prefix(4) {
                if let asset = AssetLoader.asset(photo.id), let image = await AssetLoader.image(for: asset, maxPixels: 200, network: true) { loaded.append(image) }
            }
            images = loaded
        }
    }
}

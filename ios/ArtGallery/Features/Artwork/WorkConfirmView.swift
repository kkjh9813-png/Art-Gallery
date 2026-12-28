// 고르기 전 확인: 작품 그림과 간단한 설명을 보여 주고, 맞다고 누를 때만 정합니다.
import GalleryCore
import SwiftUI

struct WorkConfirmView: View {
    let work: CatalogWork
    let preview: Data?
    var isCurrent = false
    let onConfirm: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var article: WikiArticle?
    @State private var isLoading = true

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                WorkPicture(work: work, isLarge: true).frame(maxWidth: .infinity, maxHeight: 340)
                VStack(alignment: .leading, spacing: 4) {
                    Text(work.fullTitle).font(.title3.bold())
                    if !work.caption.isEmpty { Text(work.caption).foregroundStyle(.secondary) }
                }
                if preview != nil {
                    HStack(spacing: 12) {
                        PreviewImage(data: preview).scaledToFit().frame(maxWidth: 130, maxHeight: 110)
                        Text(work.isPart ? "내가 찍은 사진이에요. 위 그림의 일부로 보여요." : "내가 찍은 사진이에요. 위 그림과 같은지 견주어 보세요.").font(.subheadline).foregroundStyle(.secondary)
                    }
                }
                VStack(alignment: .leading, spacing: 8) {
                    Text("간단한 설명").font(.headline)
                    if !work.factSentences.isEmpty { Text(work.factSentences) }
                    if let article {
                        Text(Self.intro(article.summary))
                        Link("출처: 위키백과 (CC BY-SA)", destination: article.url).font(.caption)
                    } else if isLoading { ProgressView() }
                }
                if !work.image.isEmpty, let url = URL(string: "https://www.wikidata.org/wiki/\(work.id)") { Link("그림 출처: 위키미디어 공용", destination: url).font(.caption) }
            }
            .padding()
        }
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: 8) {
                Button(action: onConfirm) { Text(isCurrent ? "네, 그대로 둘게요" : "이 작품이 맞아요").frame(maxWidth: .infinity) }.buttonStyle(.borderedProminent)
                Button { dismiss() } label: { Text("다른 작품 보기").frame(maxWidth: .infinity) }.buttonStyle(.bordered)
            }
            .controlSize(.large).padding().background(.bar)
        }
        .navigationTitle("이 작품이 맞나요?").navigationBarTitleDisplayMode(.inline)
        .task {
            article = await WikipediaClient.article(id: work.id, title: work.title, artist: work.artist)
            isLoading = false
        }
    }

    /// 앞부분만 문장 단위로 보여 줍니다.
    private static func intro(_ text: String) -> String {
        guard text.count > 320 else { return text }
        let start = String(text.prefix(320))
        return start.range(of: ". ", options: .backwards).map { String(start[..<$0.lowerBound]) + "." } ?? start + "…"
    }
}

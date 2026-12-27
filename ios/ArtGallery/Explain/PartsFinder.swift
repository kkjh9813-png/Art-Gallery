// "부분별 의미" 채우기: 위키백과 문서에서 뜻을 다룬 곳을 골라 정리하고, 없으면 널리 쓰이는 상징을 알려 줍니다.
import Foundation
import GalleryCore

@MainActor
enum PartsFinder {
    /// 비어 있거나 전에 자동으로 넣은 그대로일 때만 바꿉니다. 직접 쓴 글은 지킵니다.
    static func fill(_ artwork: Artwork, article: URL?) async {
        guard artwork.parts.isEmpty || artwork.parts == artwork.autoParts else { return }
        var lines: [String] = [], source = ""
        if let article, let text = await WikipediaClient.fullText(of: article) {
            // 기기 안 AI가 한 번에 읽을 수 있는 길이에 맞춥니다. 한글은 글자당 더 많은 자리를 차지합니다.
            let excerpt = Meanings.excerpt(text, length: article.host()?.hasPrefix("ko.") == true ? 1800 : 5500)
            let parts = await OnDeviceWriter.explainParts(of: excerpt)
            lines = parts.isEmpty ? Meanings.sentences(in: excerpt) : parts.map(\.line)
            if !lines.isEmpty { source = article.absoluteString }
        }
        if lines.isEmpty, artwork.modelContext != nil, !artwork.catalogID.isEmpty {
            lines = Meanings.commonSymbols(for: await ArtworkCatalog.shared.depicted(in: artwork.catalogID))
        }
        guard !lines.isEmpty, artwork.modelContext != nil, artwork.parts.isEmpty || artwork.parts == artwork.autoParts else { return }
        artwork.parts = lines
        artwork.autoParts = lines
        artwork.partsSource = source
        try? artwork.modelContext?.save()
    }
}

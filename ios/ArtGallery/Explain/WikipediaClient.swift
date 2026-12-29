// 위키백과에서 글 찾기. 보내는 것은 검색어(제목·작가)뿐입니다.
import Foundation
import GalleryCore

enum WikipediaClient {
    /// 사용자가 검색 버튼을 눌렀을 때
    static func search(_ query: String) async throws -> [WikiArticle] {
        for language in ["ko", "en"] {
            guard let url = Wikipedia.searchURL(query, language: language) else { continue }
            let articles = try Wikipedia.decode(try await WebClient.get(url))
            if !articles.isEmpty { return articles }
        }
        return []
    }

    /// 제목을 아는 문서의 첫머리
    static func page(_ title: String, language: String) async -> WikiArticle? {
        guard ArtworkCatalog.isOn, !title.isEmpty, !language.isEmpty, let url = Wikipedia.pageURL(title, language: language), let data = try? await WebClient.get(url) else { return nil }
        return try? Wikipedia.decode(data).first
    }

    /// 문서 전체의 글
    static func fullText(of page: URL) async -> String? {
        guard ArtworkCatalog.isOn, let url = Wikipedia.fullTextURL(of: page), let data = try? await WebClient.get(url) else { return nil }
        return try? Wikipedia.decode(data).first?.summary
    }

    /// 작품을 다룬 문서의 첫머리. 번호를 알면 그 문서를, 모르면 제목과 작가가 모두 맞는 문서만 씁니다.
    static func article(id: String, title: String, artist: String) async -> WikiArticle? {
        guard ArtworkCatalog.isOn else { return nil }
        if !id.isEmpty {
            guard let work = await ArtworkCatalog.shared.works([id]).first, !work.article.isEmpty,
                  let url = Wikipedia.pageURL(work.article, language: work.language), let data = try? await WebClient.get(url) else { return nil }
            return try? Wikipedia.decode(data).first
        }
        guard !title.isEmpty, !artist.isEmpty else { return nil }
        for language in ["ko", "en"] {
            guard let url = Wikipedia.searchURL("\(title) \(artist)", language: language), let data = try? await WebClient.get(url) else { continue }
            if let match = try? Wikipedia.decode(data).first(where: { Wikipedia.isAbout($0, title: title, artist: artist) }) { return match }
        }
        return nil
    }
}

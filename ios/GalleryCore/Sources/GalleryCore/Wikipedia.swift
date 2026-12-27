import Foundation

/// 위키백과에서 배경 설명 찾기. 작품 제목과 작가 이름(글자)만 보내며 사진은 보내지 않습니다.
public struct WikiArticle: Hashable, Sendable, Identifiable {
    public var title: String
    public var summary: String
    public var url: URL
    public var id: URL { url }
}

public enum Wikipedia {
    public static func searchURL(_ query: String, language: String) -> URL? {
        var parts = URLComponents(string: "https://\(language).wikipedia.org/w/api.php")
        parts?.queryItems = [
            "action": "query", "format": "json", "formatversion": "2", "generator": "search", "gsrsearch": query, "gsrlimit": "4",
            "prop": "extracts|info", "inprop": "url", "exintro": "1", "explaintext": "1", "exlimit": "max",
        ].sorted { $0.key < $1.key }.map { URLQueryItem(name: $0.key, value: $0.value) }
        return parts?.url
    }

    public static func decode(_ data: Data) throws -> [WikiArticle] {
        struct Response: Decodable {
            struct Query: Decodable { var pages: [Page] }
            struct Page: Decodable { var title: String; var index: Int?; var extract: String?; var fullurl: URL }
            var query: Query?
        }
        let pages = try JSONDecoder().decode(Response.self, from: data).query?.pages ?? []
        return pages.sorted { ($0.index ?? .max) < ($1.index ?? .max) }.compactMap { page in
            guard let text = page.extract?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty else { return nil }
            return WikiArticle(title: page.title, summary: text, url: page.fullurl)
        }
    }
}

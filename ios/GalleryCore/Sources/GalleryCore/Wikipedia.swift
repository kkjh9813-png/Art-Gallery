import Foundation

/// 위키백과에서 배경 설명 찾기. 작품 제목과 작가 이름(글자)만 보내며 사진은 보내지 않습니다.
public struct WikiArticle: Hashable, Sendable, Identifiable {
    public var title: String
    public var summary: String
    public var url: URL
    public var id: URL { url }
}

public enum Wikipedia {
    /// 제목을 아는 문서의 첫머리
    public static func pageURL(_ title: String, language: String) -> URL? {
        var parts = URLComponents(string: "https://\(language).wikipedia.org/w/api.php")
        parts?.queryItems = [
            "action": "query", "format": "json", "formatversion": "2", "titles": title, "redirects": "1",
            "prop": "extracts|info", "inprop": "url", "exintro": "1", "explaintext": "1",
        ].sorted { $0.key < $1.key }.map { URLQueryItem(name: $0.key, value: $0.value) }
        return parts?.url
    }

    /// 문서 전체. 그림의 부분별 뜻을 찾을 때 씁니다. 주소는 저장해 둔 출처입니다.
    public static func fullTextURL(of page: URL) -> URL? {
        guard page.scheme == "https", let host = page.host, host.hasSuffix(".wikipedia.org"), page.path.hasPrefix("/wiki/") else { return nil }
        var parts = URLComponents(string: "https://\(host)/w/api.php")
        parts?.queryItems = ["action": "query", "format": "json", "formatversion": "2", "titles": String(page.path.dropFirst(6)), "redirects": "1",
                             "prop": "extracts|info", "inprop": "url", "explaintext": "1", "exsectionformat": "wiki"]
            .sorted { $0.key < $1.key }.map { URLQueryItem(name: $0.key, value: $0.value) }
        return parts?.url
    }

    /// 찾은 문서가 정말 이 작품의 문서인지. 제목이 같고 작가 이름이 본문에 나올 때만 믿습니다.
    public static func isAbout(_ article: WikiArticle, title: String, artist: String) -> Bool {
        func key(_ text: String) -> String { text.lowercased().filter { $0.isLetter || $0.isNumber } }
        let name = key(article.title.replacingOccurrences(of: #"\s*\(.*?\)"#, with: "", options: .regularExpression))
        let titles = title.components(separatedBy: CharacterSet(charactersIn: "()/\n")).map(key).filter { $0.count > 1 }
        let family = artist.components(separatedBy: CharacterSet(charactersIn: " ,(")).map(key).filter { $0.count > 1 }.max { $0.count < $1.count }
        guard let family else { return false }
        return titles.contains(name) && key(article.summary).contains(family)
    }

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

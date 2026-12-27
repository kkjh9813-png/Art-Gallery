// 버튼을 눌렀을 때만 위키백과를 찾습니다. 보내는 것은 검색어(글자)뿐입니다.
import Foundation
import GalleryCore

enum WikipediaClient {
    static func search(_ query: String) async throws -> [WikiArticle] {
        for language in ["ko", "en"] {
            guard let url = Wikipedia.searchURL(query, language: language) else { continue }
            var request = URLRequest(url: url, timeoutInterval: 15)
            request.setValue("ArtGallery-iOS/1.0", forHTTPHeaderField: "User-Agent")
            let (data, response) = try await URLSession.shared.data(for: request)
            guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
            let articles = try Wikipedia.decode(data)
            if !articles.isEmpty { return articles }
        }
        return []
    }
}

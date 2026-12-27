// 버튼을 눌렀을 때만 위키백과를 찾습니다. 보내는 것은 검색어(글자)뿐입니다.
import Foundation
import GalleryCore

extension URLSession {
    /// 찾아본 작품과 장소가 아이폰의 임시 파일에 남지 않는 통신. 앱의 모든 인터넷 요청은 이것으로 합니다.
    static let withoutTrace = URLSession(configuration: .ephemeral)
}

enum WikipediaClient {
    static func search(_ query: String) async throws -> [WikiArticle] {
        for language in ["ko", "en"] {
            guard let url = Wikipedia.searchURL(query, language: language) else { continue }
            var request = URLRequest(url: url, timeoutInterval: 15)
            request.setValue("ArtGallery-iOS/1.0", forHTTPHeaderField: "User-Agent")
            let (data, response) = try await URLSession.withoutTrace.data(for: request)
            guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
            let articles = try Wikipedia.decode(data)
            if !articles.isEmpty { return articles }
        }
        return []
    }
}

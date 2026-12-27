// 앱의 모든 인터넷 요청이 지나는 곳. 받기만 하며 사진을 보내는 기능은 없습니다.
import Foundation

enum WebClient {
    /// 찾아본 작품과 장소가 아이폰의 임시 파일에 남지 않는 통신
    private static let session = URLSession(configuration: .ephemeral)

    static func get(_ url: URL) async throws -> Data {
        var request = URLRequest(url: url, timeoutInterval: 40)
        request.setValue("ArtGallery-iOS/1.0", forHTTPHeaderField: "User-Agent")
        var isRefused = false
        for attempt in 0..<3 {
            let (data, response) = try await session.data(for: request)
            guard let response = response as? HTTPURLResponse else { break }
            if response.statusCode == 200 { return data }
            isRefused = [401, 403].contains(response.statusCode)
            // 요청이 많다고 하면 알려 준 만큼(길어도 15초) 쉬었다가 다시 받습니다.
            guard [429, 503].contains(response.statusCode), attempt < 2 else { break }
            let wait = response.value(forHTTPHeaderField: "Retry-After").flatMap(Double.init) ?? 3
            try await Task.sleep(for: .seconds(min(max(wait, 1), 15)))
        }
        throw URLError(isRefused ? .userAuthenticationRequired : .badServerResponse)
    }
}

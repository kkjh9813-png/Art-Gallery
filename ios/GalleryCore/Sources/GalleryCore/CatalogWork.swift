import Foundation

/// 위키데이터에서 가져온 작품 한 점의 정보
public struct CatalogWork: Codable, Hashable, Sendable, Identifiable {
    public var id: String           // 위키데이터 번호
    public var title: String
    public var originalTitle: String
    public var artist: String
    public var year: String
    public var medium: String
    public var movement: String
    public var collection: String
    public var language: String     // 설명의 언어(ko, en). 없으면 빈칸
    public var article: String      // 위키백과 문서 제목
    public var isPart = false       // 내 사진이 이 그림의 일부만 찍은 것으로 보이는지

    public init(id: String, title: String, originalTitle: String = "", artist: String = "", year: String = "", medium: String = "", movement: String = "",
                collection: String = "", language: String = "", article: String = "") {
        self.id = id
        self.title = title
        self.originalTitle = originalTitle
        self.artist = artist
        self.year = year
        self.medium = medium
        self.movement = movement
        self.collection = collection
        self.language = language
        self.article = article
    }

    public var fullTitle: String { originalTitle.isEmpty || originalTitle == title ? title : "\(title) (\(originalTitle))" }
    public var caption: String { [artist, year].filter { !$0.isEmpty }.joined(separator: ", ") }

    /// 확인된 사실만으로 만든 설명. AI를 쓸 수 없어도 항상 나옵니다.
    public var factSentences: String {
        var lines: [String] = []
        if !artist.isEmpty { lines.append(year.isEmpty ? "\(artist)의 작품입니다." : "\(artist)의 \(year) 작품입니다.") } else if !year.isEmpty { lines.append("\(year) 작품입니다.") }
        if !movement.isEmpty { lines.append("사조는 \(movement)입니다.") }
        if !medium.isEmpty { lines.append("재료는 \(medium)입니다.") }
        if !collection.isEmpty { lines.append("소장처는 \(collection)입니다.") }
        return lines.joined(separator: " ")
    }

}

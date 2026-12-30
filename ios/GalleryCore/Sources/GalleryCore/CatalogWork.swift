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
    public var artistOriginal = ""  // 작가의 영문 이름. 여럿이 함께 만든 작품이면 빈칸
    public var artistNative = ""    // 작가가 쓰던 언어의 이름
    public var englishTitle = ""
    public var image = ""           // 위키미디어 공용의 그림 파일 이름
    public var artistLanguage = ""  // 작가를 다룬 위키백과 문서
    public var artistArticle = ""
    public var isPart = false       // 내 사진이 이 그림의 일부만 찍은 것으로 보이는지
    public var isDistant = false    // 많이 닮지는 않았지만 참고로 보여 주는 후보인지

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

    public var fullTitle: String { originalTitle.isEmpty || originalTitle == title ? title : "\(originalTitle) (\(title))" }
    /// 예전 방식("한국어 (영어)")으로 저장된 제목을 알아보는 데 씁니다.
    public var formerTitle: String { englishTitle.isEmpty || englishTitle == title ? title : "\(title) (\(englishTitle))" }
    /// 제작 연도의 숫자. 세기만 알면 nil
    public var yearNumber: Int? { year.hasSuffix("년") && !year.hasPrefix("기원전") ? Int(year.filter(\.isNumber)) : nil }
    public var artistNames: [String] { [artist, artistNative, artistOriginal].filter { !$0.isEmpty } }
    /// 제목처럼 "원어 (한국어)"
    public var fullArtist: String { Self.fullName(artist, original: artistNative.isEmpty ? artistOriginal : artistNative) }
    public static func fullName(_ name: String, original: String) -> String { original.isEmpty || original == name ? name : "\(original) (\(name))" }
    public var caption: String { [fullArtist, year].filter { !$0.isEmpty }.joined(separator: ", ") }

    /// 명판에서 읽은 제목이 이 작품의 제목인지
    public func isTitled(_ text: String) -> Bool {
        func key(_ text: String) -> String { text.folding(options: .diacriticInsensitive, locale: nil).precomposedStringWithCanonicalMapping.lowercased().filter { $0.isLetter || $0.isNumber } }
        let name = key(text)
        return !name.isEmpty && [title, originalTitle, englishTitle].map(key).contains { $0 == name || (min($0.count, name.count) >= 6 && ($0.contains(name) || name.contains($0))) }
    }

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

import Foundation

/// 작품을 걸러 내는 데 필요한 정보
public struct ArtworkFacts: Sendable {
    public var country: String
    public var city: String
    public var placeID: UUID?
    public var exhibitionID: UUID?
    /// 찍은 곳의 현지 날짜 'YYYY-MM-DD'
    public var day: String?
    public var isFavorite: Bool
    public var searchText: String
    public init(country: String = "", city: String = "", placeID: UUID? = nil, exhibitionID: UUID? = nil, day: String? = nil,
                isFavorite: Bool = false, searchText: String = "") {
        self.country = country
        self.city = city
        self.placeID = placeID
        self.exhibitionID = exhibitionID
        self.day = day
        self.isFavorite = isFavorite
        self.searchText = searchText
    }
}

public struct ArtworkFilter: Equatable, Sendable {
    public var text = ""
    public var country = ""
    public var city = ""
    public var placeID: UUID?
    public var exhibitionID: UUID?
    public var from: String?
    public var to: String?
    public var favoritesOnly = false
    public init() {}

    /// 검색어를 뺀, 켜져 있는 조건의 수
    public var activeCount: Int {
        [!country.isEmpty, !city.isEmpty, placeID != nil, exhibitionID != nil, from != nil || to != nil, favoritesOnly].filter { $0 }.count
    }

    public func matches(_ art: ArtworkFacts) -> Bool {
        if !country.isEmpty && art.country != country { return false }
        if !city.isEmpty && art.city != city { return false }
        if let placeID, art.placeID != placeID { return false }
        if let exhibitionID, art.exhibitionID != exhibitionID { return false }
        if favoritesOnly && !art.isFavorite { return false }
        if from != nil || to != nil {
            guard let day = art.day else { return false }
            if let from, day < from { return false }
            if let to, day > to { return false }
        }
        let haystack = art.searchText.lowercased()
        return text.lowercased().split(separator: " ").allSatisfy { haystack.contains($0) }
    }
}

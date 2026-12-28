// 같은 날 같은 미술관에서 본 상설 전시와 특별전을 작품 정보로 나눕니다.
import Foundation

/// 사진 한 장(또는 저장한 작품 하나)에 대해 아는 것
public struct SplitPhoto: Sendable {
    public var takenAt: Date?
    /// 작가 이름(한국어, 원어 등 아는 대로)
    public var artists: [String] = []
    public var year: Int?
    /// 이 미술관의 소장품인지. 모르면 nil
    public var isOwned: Bool?
    /// 출품작으로 기록된 전시회의 자리(shows 안의 순서)
    public var shownAt: Set<Int> = []
    /// 이 사진이 전시회 포스터·입장권이면 그 전시회의 자리
    public var poster: Int?
    /// "상설전시" 안내판인지
    public var isPermanentSign = false
    /// 명판에서 읽은 글
    public var label = ""
    public init(takenAt: Date? = nil) { self.takenAt = takenAt }
}

public enum SplitPlace: Hashable, Sendable { case permanent, show(Int) }

public struct SplitGuess: Equatable, Sendable {
    /// 단서가 전혀 없으면 nil
    public var place: SplitPlace?
    public var reason = ""
    /// 확실하지 않아 사용자에게 확인받을 것
    public var needsCheck = false
    public init(place: SplitPlace? = nil, reason: String = "", needsCheck: Bool = false) {
        self.place = place
        self.reason = reason
        self.needsCheck = needsCheck
    }
}

public enum VisitSplit {
    /// 단서가 있는 사진과 이만큼 떨어지면 확인을 받습니다.
    static let farSeconds: TimeInterval = 20 * 60

    /// - Parameters:
    ///   - photos: 찍은 순서대로
    ///   - shows: 그날 열리던 전시회 이름
    ///   - visited: 포스터를 찍었거나 사용자가 골라서, 다녀온 것이 분명한 전시회
    ///   - artists: 이 미술관과 관련된 작가 이름들. 전시회 이름이 작가 이름인지 알아보는 데 씁니다.
    public static func split(_ photos: [SplitPhoto], shows: [String], visited: Set<Int>, artists: [[String]] = []) -> [SplitGuess] {
        guard !shows.isEmpty else { return photos.map { _ in SplitGuess() } }
        // 작가 이름을 내건 전시회
        let known = artists + photos.map(\.artists)
        let solo = Set(shows.indices.filter { i in isSolo(shows[i]) && known.contains { names in names.contains { isNamed($0, in: shows[i]) } } })

        // 1. 작품 자체의 단서: 출품 기록, 전시회 이름 속 작가와 연도
        var clues = photos.map { photo -> SplitGuess in
            if let poster = photo.poster { return SplitGuess(place: .show(poster), reason: "전시회 포스터·입장권") }
            if photo.isPermanentSign { return SplitGuess(place: .permanent, reason: "상설 전시 안내판") }
            if let shown = photo.shownAt.sorted().first(where: { visited.contains($0) }) ?? photo.shownAt.min() { return SplitGuess(place: .show(shown), reason: "이 전시회 출품작으로 기록된 작품") }
            let named = solo.filter { i in photo.artists.contains { isNamed($0, in: shows[i]) } }
            guard let show = named.sorted().first(where: { visited.contains($0) }) ?? named.min() else { return SplitGuess() }
            if let range = years(in: shows[show]), let year = photo.year, !range.contains(year) {
                return SplitGuess(place: .permanent, reason: "전시회가 다루는 시기(\(range.lowerBound)~\(range.upperBound))가 아닌 작품", needsCheck: true)
            }
            return SplitGuess(place: .show(show), reason: "전시회 이름에 있는 작가의 작품")
        }

        // 2. 다녀온 전시회를 알고 나서야 쓸 수 있는 단서: 다른 작가, 소장품, 빌려 온 작품
        let seen = visited.union(clues.compactMap { if case .show(let i) = $0.place { i } else { nil } })
        guard !seen.isEmpty else { return photos.map { _ in SplitGuess() } }
        for i in photos.indices where clues[i].place == nil {
            let photo = photos[i], only = seen.count == 1 ? seen.first : nil
            if !photo.artists.isEmpty, seen.isSubset(of: solo) {
                clues[i] = SplitGuess(place: .permanent, reason: "전시회 이름에 없는 작가의 작품")
            } else if let only, !solo.contains(only), photo.isOwned == false || isLoan(photo.label) {
                clues[i] = SplitGuess(place: .show(only), reason: "다른 곳에서 빌려 온 작품")
            } else if photo.isOwned == true {
                clues[i] = SplitGuess(place: .permanent, reason: "이 미술관의 소장품", needsCheck: true)
            }
        }
        // 상설을 본 흔적이 없고 전시회가 하나뿐이면 모두 그 전시회로 봅니다.
        guard clues.contains(where: { $0.place == .permanent }) || seen.count > 1 else {
            return clues.map { $0.place == nil ? SplitGuess(place: .show(seen.first!)) : $0 }
        }

        // 3. 단서가 없는 사진은 앞뒤 사진을 따라갑니다.
        return photos.indices.map { i in
            if clues[i].place != nil { return clues[i] }
            let before = clues[..<i].lastIndex { $0.place != nil }
            let after = clues[(i + 1)...].firstIndex { $0.place != nil && photos.indices.contains(i) }
            func gap(_ other: Int?) -> TimeInterval {
                guard let other, let here = photos[i].takenAt, let there = photos[other].takenAt else { return .greatestFiniteMagnitude }
                return abs(here.timeIntervalSince(there))
            }
            // 뒤에 나오는 안내판과 포스터는 그다음 사진부터의 단서입니다.
            let afterIsDoor = after.map { photos[$0].poster != nil || photos[$0].isPermanentSign } ?? false
            guard let nearest = before == nil ? after : after == nil || afterIsDoor || gap(before) <= gap(after) ? before : after else { return SplitGuess() }
            let agrees = before != nil && after != nil && clues[before!].place == clues[after!].place
            return SplitGuess(place: clues[nearest].place, reason: "앞뒤에 찍은 사진을 따라 나눔", needsCheck: !agrees || gap(nearest) > farSeconds)
        }
    }

    // MARK: 이름과 글 알아보기

    static func words(_ text: String) -> [String] {
        text.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "en_US_POSIX")).precomposedStringWithCanonicalMapping.lowercased()
            .split { !$0.isLetter && !$0.isNumber }.map(String.init)
    }

    /// 전시회 이름에 이 작가의 성(이름의 마지막 낱말)이 있는지
    public static func isNamed(_ artist: String, in title: String) -> Bool {
        let bare = artist.replacingOccurrences(of: #"\s*\(.*?\)"#, with: "", options: .regularExpression)
        guard let family = words(bare).last, family.count >= 2, !family.allSatisfy(\.isNumber) else { return false }
        let title = words(title)
        if family.unicodeScalars.contains(where: { $0.value >= 0xAC00 && $0.value <= 0xD7A3 }) {
            // 한국어는 조사가 붙고 이름을 붙여 쓰기도 합니다. 다른 낱말의 일부(모네타)는 아닙니다.
            return title.contains { word in
                guard let found = word.range(of: family) else { return false }
                let before = word[..<found.lowerBound], after = word[found.upperBound...]
                return (before.isEmpty || family.count >= 3 || before.hasSuffix("반")) && (after.first.map { "의와과를을은는이가에로전".contains($0) } ?? true)
            }
        }
        return family.count >= 3 && title.contains(family)
    }

    /// 작가 이름이 들어 있어도 여러 작가를 함께 다루는 전시는 뺍니다.
    public static func isSolo(_ title: String) -> Bool {
        title.range(of: #"에서|까지|부터|시대|친구|컬렉션|소장품|인상파|인상주의|impressionnis|impressionis|collect|legs |friends|circle|age of|\bfrom\b|\bcontempora|\bde .+ à "#, options: [.regularExpression, .caseInsensitive]) == nil
    }

    /// 이름에 적힌 연도 범위. 예: (1865-1885)
    static func years(in title: String) -> ClosedRange<Int>? {
        guard let found = title.range(of: #"1[0-9]{3}\s*[-–—~]\s*(?:1[0-9]{3}|20[0-9]{2})"#, options: .regularExpression) else { return nil }
        let numbers = title[found].split { !$0.isNumber }.compactMap { Int($0) }
        return numbers.count == 2 && numbers[0] < numbers[1] ? numbers[0]...numbers[1] : nil
    }

    static func isLoan(_ label: String) -> Bool {
        label.range(of: #"대여|개인 소장|개인소장|private collection|collection particulière|on loan|\bloan\b|\blent by|\bprêt\b|courtesy of|leihgabe"#, options: [.regularExpression, .caseInsensitive]) != nil
    }

    /// 상설 전시 안내판인지. 특별전 안내가 함께 적힌 층별 안내도는 아닙니다.
    public static func isPermanentSign(_ text: String) -> Bool {
        func has(_ pattern: String) -> Bool { text.range(of: pattern, options: [.regularExpression, .caseInsensitive]) != nil }
        return text.count < 400 && has(#"상설\s*전시|상설관|permanent (?:collection|exhibition)|collections? permanentes?|ständige (?:sammlung|ausstellung)|collezione permanente|colección permanente|常設展"#)
            && !has(#"특별\s*전|기획\s*전|temporary|special exhibition|expositions? temporaire|sonderausstellung|特別展|企画展"#)
    }
}

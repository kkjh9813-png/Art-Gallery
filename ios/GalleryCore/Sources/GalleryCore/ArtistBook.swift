// 표기가 다른 같은 작가를 한 사람으로 묶습니다. 예: "르누아르", "Auguste Renoir", "오귀스트 르누아르"
import Foundation

public struct ArtistBook: Sendable {
    /// 작가마다 알려진 이름들
    private var people: [[String]] = []
    private var byName: [String: Int] = [:]
    private var byFamily: [String: Set<Int>] = [:]

    /// - Parameter known: 같은 사람의 여러 이름을 묶은 목록
    public init(_ known: [[String]] = []) { for names in known { add(names) } }

    public mutating func add(_ names: [String]) {
        let names = names.map(Self.tidy).filter { !Self.key($0).isEmpty }
        guard !names.isEmpty else { return }
        let index = names.compactMap { byName[Self.key($0)] }.first ?? people.count
        if index == people.count { people.append([]) }
        for name in names where byName[Self.key(name)] == nil {
            people[index].append(name)
            byName[Self.key(name)] = index
            if let family = VisitSplit.words(name).last { byFamily[family, default: []].insert(index) }
        }
    }

    /// 같은 작가면 같은 값. 작가를 모르면 빈칸
    public func id(of name: String) -> String {
        let name = Self.tidy(name)
        guard !Self.isUnknown(name) else { return "" }
        return person(name).map { Self.key(people[$0][0]) } ?? Self.key(name)
    }

    /// 보여 줄 이름(한국어가 있으면 한국어)과 다른 표기
    public func names(of name: String) -> (main: String, other: String) {
        let name = Self.tidy(name)
        let all = person(name).map { people[$0] } ?? [name]
        let main = all.first(where: Self.isKorean) ?? all[0]
        return (main, all.first { !Self.isKorean($0) && $0 != main } ?? "")
    }

    /// "원어 (한국어)". 모르는 작가면 적힌 그대로
    public func fullName(of name: String) -> String {
        guard !Self.isUnknown(Self.tidy(name)), person(Self.tidy(name)) != nil else { return name }
        let names = names(of: name)
        return CatalogWork.fullName(names.main, original: names.other)
    }

    private func person(_ name: String) -> Int? {
        if let same = byName[Self.key(name)] { return same }
        // 성만 적었거나 이름 일부가 빠진 표기. 후보가 한 사람뿐일 때만 믿습니다.
        let words = VisitSplit.words(name)
        guard let family = words.last, let found = byFamily[family] else { return nil }
        let matches = found.filter { index in people[index].contains { other in let other = VisitSplit.words(other); return other.last == family && Set(words).isSubset(of: other) } }
        return matches.count == 1 ? matches.first : nil
    }

    /// 생몰 연도와 괄호 안의 말을 뺍니다.
    static func tidy(_ name: String) -> String {
        name.replacingOccurrences(of: #"\s*[(\[].*?[)\]]|,?\s*\d{4}\s*[-–—~].*$|\s*[,;]\s*$"#, with: "", options: .regularExpression).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func isUnknown(_ name: String) -> Bool {
        key(name).isEmpty || name.range(of: #"^(작자|작가)?\s*(미상|불명)$|^(unknown|anonymous|anonyme|unbekannt)( artist| maker)?$"#, options: [.regularExpression, .caseInsensitive]) != nil
    }
    private static func key(_ name: String) -> String { VisitSplit.words(name).joined() }
    private static func isKorean(_ name: String) -> Bool { name.unicodeScalars.contains { $0.value >= 0xAC00 && $0.value <= 0xD7A3 } }
}

import Foundation

/// 명판에서 읽은 글을 제목·작가·연도·재료로 나눈 결과. 자신 없는 항목은 비워 둡니다.
public struct ParsedLabel: Equatable, Sendable {
    public var title = ""
    public var artist = ""
    public var year = ""
    public var medium = ""
    public init(title: String = "", artist: String = "", year: String = "", medium: String = "") {
        self.title = title
        self.artist = artist
        self.year = year
        self.medium = medium
    }
}

public enum LabelParser {
    static let mediumWords = [
        "oil on", "tempera", "acrylic", "watercolo", "gouache", "ink on", "pastel", "charcoal", "bronze", "marble", "woodcut",
        "lithograph", "etching", "engraving", "screenprint", "gelatin silver", "mixed media", "graphite", "huile sur", "öl auf",
        "olio su", "óleo sobre", "캔버스에", "종이에", "비단에", "패널에", "나무에", "유채", "수채", "수묵", "아크릴", "템페라", "청동",
        "대리석", "석판", "목판", "동판", "혼합 매체", "혼합매체", "도자", "백자", "청자",
    ]
    private static let yearPattern = #"(?:(?:c\.|ca\.|circa|약)\s*)?(?:1[0-9]{3}|20[0-9]{2})(?:\s*[-–—/]\s*[0-9]{2,4})?(?:\s*년)?"#
    /// '(1853–1890)', 'Dutch, 1853–1890', 'b. 1962', '1962년생'
    private static let lifePattern = #"(?:1[0-9]{3}|20[0-9]{2})\s*[-–—~]\s*(?:1[0-9]{3}|20[0-9]{2})|\b(?:b\.|born)\s*(?:in\s*)?[0-9]{4}|[0-9]{4}\s*년?\s*(?:생|출생)"#

    public static func parse(_ text: String) -> ParsedLabel {
        var result = ParsedLabel()
        var lines = text.split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { $0.contains(where: \.isLetter) || $0.range(of: yearPattern, options: .regularExpression) != nil }

        if let index = lines.firstIndex(where: { line in mediumWords.contains { line.lowercased().contains($0) } }) {
            result.medium = remove(yearPattern, from: lines[index])
            result.year = match(yearPattern, in: lines[index])
            lines.remove(at: index)
        }
        // 생몰 연도가 적힌 줄이 작가입니다. 국적과 연도만 있으면 바로 윗줄이 이름입니다.
        if let index = lines.firstIndex(where: { isLife($0) }) {
            let name = artistName(lines[index])
            if name.isEmpty || isNationality(name), index > 0 {
                result.artist = tidy(lines[index - 1])
                lines.removeSubrange((index - 1)...index)
            } else {
                result.artist = name
                lines.remove(at: index)
            }
        }
        // 남은 줄 중 첫 번째 짧은 줄이 제목입니다. 긴 줄은 설명글입니다.
        if let index = lines.firstIndex(where: { $0.count <= 80 && !remove(yearPattern, from: $0).isEmpty }) {
            if result.year.isEmpty { result.year = match(yearPattern, in: lines[index]) }
            result.title = remove(yearPattern, from: lines[index])
            lines.remove(at: index)
        }
        if result.year.isEmpty, let line = lines.first(where: { $0.count <= 20 && !match(yearPattern, in: $0).isEmpty }) {
            result.year = match(yearPattern, in: line)
        }
        return result
    }

    /// AI가 나눈 결과에서 명판에 실제로 있는 글자만 받아들이고, 나머지는 규칙으로 나눈 값을 씁니다.
    public static func merge(_ guess: ParsedLabel, rules: ParsedLabel, source: String) -> ParsedLabel {
        func key(_ text: String) -> String { text.lowercased().filter { $0.isLetter || $0.isNumber } }
        let all = key(source)
        func pick(_ value: String, _ fallback: String) -> String {
            let tidied = value.trimmingCharacters(in: .whitespacesAndNewlines)
            return !key(tidied).isEmpty && all.contains(key(tidied)) ? tidied : fallback
        }
        return ParsedLabel(title: pick(guess.title, rules.title), artist: pick(guess.artist, rules.artist),
                           year: pick(guess.year, rules.year), medium: pick(guess.medium, rules.medium))
    }

    private static func isLife(_ line: String) -> Bool {
        // '1888-1889'처럼 차이가 작으면 생몰 연도가 아니라 제작 기간입니다.
        guard line.count <= 80, let range = line.range(of: lifePattern, options: [.regularExpression, .caseInsensitive]) else { return false }
        let years = line[range].split(whereSeparator: { !$0.isNumber }).compactMap { Int($0) }
        return years.count < 2 || years[1] - years[0] >= 15
    }

    private static func artistName(_ line: String) -> String {
        let cut = line.firstIndex(of: "(") ?? line.endIndex
        return remove(lifePattern, from: String(line[..<cut]))
    }

    private static func isNationality(_ text: String) -> Bool {
        let words = text.lowercased()
        return ["american", "dutch", "french", "german", "italian", "spanish", "british", "english", "korean", "japanese", "chinese",
                "austrian", "norwegian", "belgian", "flemish", "russian", "swiss", "danish"].contains { words.hasPrefix($0) }
    }

    private static func match(_ pattern: String, in text: String) -> String {
        text.range(of: pattern, options: [.regularExpression, .caseInsensitive]).map { String(text[$0]) } ?? ""
    }

    private static func remove(_ pattern: String, from text: String) -> String {
        tidy(text.replacingOccurrences(of: pattern, with: "", options: [.regularExpression, .caseInsensitive]))
    }

    private static func tidy(_ text: String) -> String {
        text.replacingOccurrences(of: #"\(\s*\)"#, with: "", options: .regularExpression)
            .trimmingCharacters(in: CharacterSet(charactersIn: " ,;·.()[]").union(.whitespaces))
    }
}

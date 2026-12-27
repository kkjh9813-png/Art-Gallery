// 포스터·입장권·벽 안내문에서 읽은 글자로 전시회 이름과 기간을 짐작합니다.
import Foundation

/// 사진에서 읽은 글 한 줄. 크기와 위치는 사진 높이를 1로 본 값이고, top은 위에서부터 잰 값입니다.
public struct TextLine: Hashable, Sendable {
    public var text: String
    public var height: Double
    public var top: Double
    public init(_ text: String, height: Double, top: Double) {
        self.text = text
        self.height = height
        self.top = top
    }
}

public struct PosterReading: Hashable, Sendable {
    public var title: String
    /// 시각이 없는 날짜(UTC 자정)
    public var start: Date?
    public var end: Date?
    public init(title: String, start: Date? = nil, end: Date? = nil) {
        self.title = title
        self.start = start
        self.end = end
    }
    public var period: String { DateText.period(start, end) }
    /// 찍은 날에 열리던 기간까지 읽었으면 믿고 채웁니다. 이름만 읽었으면 후보로만 보여 줍니다.
    public var isSure: Bool { start != nil && end != nil }
    /// 같은 전시회인지. 글자를 조금 다르게 읽었어도 기간이 똑같으면 같은 것으로 봅니다.
    public func isSame(as other: PosterReading) -> Bool {
        (isSure && start == other.start && end == other.end) || PosterText.key(title) == PosterText.key(other.title)
    }
}

public enum PosterText {
    /// 전시회 이름 후보(그럴듯한 순서). 작품 명판처럼 전시 안내가 아니면 비어 있습니다.
    public static func read(_ lines: [TextLine], on date: Date?, at museum: Museum?) -> [PosterReading] {
        let text = lines.map(\.text).joined(separator: " ")
        let periods = periods(in: text)
        let day = date.map { dayKey($0, timeZoneID: museum?.timeZoneID) }
        let period = periods.first { range in day.map { dayKey(range.start, timeZoneID: "UTC") <= $0 && $0 <= dayKey(range.end, timeZoneID: "UTC") } ?? true }
        // 기간이 적혀 있는데 찍은 날이 들어가지 않으면 다음 전시나 다른 곳의 광고입니다.
        if period == nil && !periods.isEmpty { return [] }
        let marked = markedTitles(in: text)
        let isTicket = has(#"입장권|관람권|초대권|\bticket|\badmit\b|\badmission"#, in: text)
        let isAbout = has(#"전시|특별전|기획전|회고전|개인전|exhibition"#, in: text)

        var titles: [String] = []
        if period != nil || isTicket { titles = marked + largeTitles(lines, museum: museum) } else if isAbout { titles = marked }
        var seen = Set<String>()
        return titles.filter { seen.insert(key($0)).inserted }.prefix(3).map { PosterReading(title: $0, start: period?.start, end: period?.end) }
    }

    /// 여러 사진에서 읽은 후보를 합칩니다. 여러 번 나온 이름과 기간이 있는 것을 앞에 둡니다.
    public static func merge(_ readings: [[PosterReading]]) -> [PosterReading] {
        var order: [String] = [], best: [String: PosterReading] = [:], count: [String: Int] = [:]
        for reading in readings.flatMap({ $0 }) {
            let name = key(reading.title)
            if best[name] == nil { order.append(name); best[name] = reading } else if best[name]?.start == nil { best[name] = reading }
            count[name, default: 0] += 1
        }
        func rank(_ name: String) -> Int { (best[name]?.start != nil ? 100 : 0) + (count[name] ?? 0) }
        return order.enumerated().sorted { (rank($0.element), -$0.offset) > (rank($1.element), -$1.offset) }.prefix(4).compactMap { best[$0.element] }
    }

    /// 한 장소에서 이어 찍은 사진을 전시회별로 나눕니다. 포스터를 찍은 뒤의 사진은 다음 포스터가 나올 때까지 그 전시회 것으로 봅니다.
    /// 순서대로 사진마다 읽은 전시회(포스터가 아니면 nil)를 받습니다. 포스터만 잇달아 찍었으면 어느 쪽인지 몰라 후보를 둘 다 남깁니다.
    public static func divide(_ photos: [PosterReading?]) -> [(photos: [Int], posters: [PosterReading])] {
        var parts: [(photos: [Int], posters: [PosterReading], hasArt: Bool)] = []
        for (index, poster) in photos.enumerated() {
            if parts.isEmpty { parts.append(([], [], false)) }
            let now = parts.count - 1
            if let poster, !parts[now].posters.contains(where: { $0.isSame(as: poster) }) {
                if parts[now].hasArt, !parts[now].posters.isEmpty {
                    parts.append(([index], [poster], false))
                    continue
                }
                parts[now].posters.append(poster)
            }
            parts[now].photos.append(index)
            if poster == nil { parts[now].hasArt = true }
        }
        // 나오는 길에 포스터만 찍고 끝났으면 새 묶음으로 만들지 않습니다.
        if parts.count > 1, let last = parts.last, !last.hasArt {
            parts.removeLast()
            parts[parts.count - 1].photos += last.photos
        }
        // 갔던 전시회로 돌아왔으면 한 묶음으로 합칩니다.
        var result: [(photos: [Int], posters: [PosterReading])] = []
        for part in parts {
            if part.posters.count == 1, let same = result.firstIndex(where: { $0.posters.count == 1 && $0.posters[0].isSame(as: part.posters[0]) }) {
                result[same].photos += part.photos
            } else { result.append((part.photos, part.posters)) }
        }
        return result
    }

    // MARK: 기간

    /// "2025.6.1(일) ~ 9.30", "2025년 6월 1일 – 2025년 9월 30일", "June 1 – September 30, 2025"
    static func periods(in text: String) -> [(start: Date, end: Date)] {
        let day = #"(?:'?((?:20)?\d\d)\s*[.\-/년]\s*)?(\d{1,2})\s*[.\-/월]\s*(\d{1,2})(?!\d)\s*[.일]?\s*(?:[(\[][^)\]]{1,4}[)\]])?"#
        let pattern = #"(?<![\d.:])"# + day + #"\s*(?:[-–—−~∼〜～]|부터|to\b|until\b)\s*"# + day + #"(?:\s*,?\s*(20\d\d)(?!\s*[.\-/년\d]))?"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive) else { return [] }
        let source = numericMonths(text)
        return regex.matches(in: source, range: NSRange(source.startIndex..., in: source)).compactMap { match in
            func number(_ index: Int) -> Int? { Range(match.range(at: index), in: source).flatMap { Int(source[$0]) } }
            func year(_ index: Int) -> Int? { number(index).map { $0 < 100 ? $0 + 2000 : $0 } }
            guard let m1 = number(2), let d1 = number(3), let m2 = number(5), let d2 = number(6) else { return nil }
            let last = year(4) ?? year(7)
            let isNextYear = (m2, d2) < (m1, d1)
            guard let y1 = year(1) ?? last.map({ isNextYear ? $0 - 1 : $0 }) else { return nil } // 해가 없으면 관람 시간일 수 있습니다.
            let y2 = last ?? (isNextYear ? y1 + 1 : y1)
            guard let start = ExhibitionListing.date(String(format: "%04d%02d%02d", y1, m1, d1)), let end = ExhibitionListing.date(String(format: "%04d%02d%02d", y2, m2, d2)),
                  start <= end, end.timeIntervalSince(start) < 10 * 366 * 86_400 else { return nil }
            return (start, end)
        }
    }

    /// 영어 달 이름을 "2025.6.1" 꼴로 바꿉니다.
    private static func numericMonths(_ text: String) -> String {
        var result = text
        for (index, name) in ["jan", "feb", "mar", "apr", "may", "jun", "jul", "aug", "sep", "oct", "nov", "dec"].enumerated() {
            let month = #"\b"# + name + #"[a-z]*\.?"#, number = "\(index + 1)"
            for (pattern, template) in [
                (#"\b(\d{1,2})(?:st|nd|rd|th)?\s+"# + month + #",?\s*(20\d\d)"#, "$2.\(number).$1"),
                (month + #"\s+(\d{1,2})(?:st|nd|rd|th)?\s*,\s*(20\d\d)"#, "$2.\(number).$1"),
                (#"\b(\d{1,2})(?:st|nd|rd|th)?\s+"# + month + #"(?=\s*[-–—~]|\s+to\b)"#, "\(number).$1"),
                (month + #"\s+(\d{1,2})(?:st|nd|rd|th)?(?=\s*[-–—~]|\s+to\b)"#, "\(number).$1"),
            ] { result = result.replacingOccurrences(of: pattern, with: template, options: [.regularExpression, .caseInsensitive]) }
        }
        return result
    }

    // MARK: 이름

    /// 《이름》이나 "전시명: 이름"
    private static func markedTitles(in text: String) -> [String] {
        var found: [String] = []
        for pattern in [#"[《≪]\s*([^》≫]{2,60}?)\s*[》≫]"#, #"<<\s*([^>]{2,60}?)\s*>>"#, #"전시(?:회)?\s*명\s*[:：]?\s*([^:：]{2,40}?)(?=\s+(?:\S+\s*[:：]|기간|장소|일시|20\d\d)|$)"#] {
            guard let regex = try? NSRegularExpression(pattern: pattern) else { continue }
            found += regex.matches(in: text, range: NSRange(text.startIndex..., in: text)).compactMap { Range($0.range(at: 1), in: text).map { String(text[$0]) } }
        }
        return found.map(tidy).filter(isName)
    }

    /// 가장 큰 글자가 이름입니다. 두세 줄로 나뉜 이름은 이어 붙입니다.
    private static func largeTitles(_ lines: [TextLine], museum: Museum?) -> [String] {
        var rest = lines.filter { isTitleLine($0.text, museum: museum) }.sorted { $0.top < $1.top }
        var titles: [String] = []
        while titles.count < 2, let big = rest.max(by: { $0.height < $1.height }), let center = rest.firstIndex(of: big) {
            func belongs(_ a: TextLine, _ b: TextLine) -> Bool { min(a.height, b.height) >= big.height * 0.65 && b.top - (a.top + a.height) <= big.height * 0.9 }
            var low = center, high = center
            while low > 0, center - low < 2, belongs(rest[low - 1], rest[low]) { low -= 1 }
            while high < rest.count - 1, high - center < 2, belongs(rest[high], rest[high + 1]) { high += 1 }
            let title = tidy(rest[low...high].map(\.text).joined(separator: " "))
            titles.append(title.count <= 60 ? title : tidy(big.text))
            rest.removeSubrange(low...high)
        }
        return titles.filter(isName)
    }

    private static func isTitleLine(_ text: String, museum: Museum?) -> Bool {
        let line = tidy(text)
        guard isName(line), line.count <= 60, periods(in: line).isEmpty else { return false }
        if let museum, ExhibitionListing.sameName(line, museum.name), line.count <= museum.name.count + 6 { return false }
        if has(#"^(주최|주관|후원|협찬|협력|문의|관람|매표|운영|휴관|장소|기간|일시|성인|청소년|어린이|유아|일반|무료|유료|전시\s*(기간|장소|시간)|예매|발권|예약|이용)"#, in: line) { return false }
        if has(#"^(제?\s*\d+\s*(전시실|전시장|관|층)|(20)?\d\d\s*년?|전시(회|실|장|안내)?|특별전(시)?|기획전(시)?|입장권|관람권|초대권|(the\s+)?exhibitions?|tickets?|admission|admit one|adult|open(ing)? hours?)$"#, in: line) { return false }
        return !has(#"www\.|https?:|@|\d\d?\s*[:：]\s*\d\d|\d\s*원|₩|[€$£]\s*\d|\d{2,4}-\d{3,4}|\b(museum|gallery) of\b|(미술관|박물관|갤러리|전시관|전시실|아트센터|미술센터|문화재단)$"#, in: line)
    }

    private static func isName(_ text: String) -> Bool { text.filter(\.isLetter).count >= 2 }
    private static func has(_ pattern: String, in text: String) -> Bool { text.range(of: pattern, options: [.regularExpression, .caseInsensitive]) != nil }
    static func key(_ text: String) -> String { text.lowercased().filter { $0.isLetter || $0.isNumber } }
    private static func tidy(_ text: String) -> String {
        text.replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression).trimmingCharacters(in: CharacterSet(charactersIn: " ,;·|《》≪≫<>「」『』\"“”"))
    }
}

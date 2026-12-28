// 사진을 찍은 날 그 미술관에서 열리던 전시회를 고르는 규칙
import Foundation

public struct FoundExhibition: Hashable, Sendable {
    public var title: String
    /// 시각이 없는 날짜(UTC 자정)
    public var start: Date
    public var end: Date
    public var place: String
    public var coordinate: Coordinate?
    /// 위키데이터 번호. 다른 자료에서 찾았으면 빈칸
    public var id = ""

    public init(title: String, start: Date, end: Date, place: String, coordinate: Coordinate? = nil) {
        self.title = title
        self.start = start
        self.end = end
        self.place = place
        self.coordinate = coordinate
    }
    public var period: String { DateText.period(start, end) }
}

public enum ExhibitionListing {
    /// all: 그날 그곳에서 열리던 전시회. best: 하나뿐이고 장소까지 확실해서 미리 골라 둘 만한 것
    public static func pick(_ shows: [FoundExhibition], on date: Date, at museum: Museum) -> (best: FoundExhibition?, all: [FoundExhibition]) {
        let day = dayKey(date, timeZoneID: museum.timeZoneID)
        func length(_ show: FoundExhibition) -> TimeInterval { show.end.timeIntervalSince(show.start) }
        var seen = Set<FoundExhibition>()
        var sure: [FoundExhibition] = [], nearby: [FoundExhibition] = []
        // 10년 넘는 기간은 대개 잘못 적힌 자료라 뺍니다.
        for show in shows where length(show) < 10 * 366 * 86_400 && dayKey(show.start, timeZoneID: "UTC") <= day && day <= dayKey(show.end, timeZoneID: "UTC") && seen.insert(show).inserted {
            let distance = show.coordinate.flatMap { point in museum.coordinate.map(point.meters(to:)) }
            let isNamed = sameName(show.place, museum.name)
            if isNamed, let distance, distance <= 1000 { sure.append(show) }
            else if isNamed && distance == nil { nearby.append(show) }
            else if let distance, distance <= 250 { nearby.append(show) }
        }
        // 짧게 열린 기획전을 앞에 둡니다. 2년 넘게 열리는 상설전은 저절로 고르지 않습니다.
        let all = sure.sorted { length($0) < length($1) } + nearby.sorted { length($0) < length($1) }
        let isSure = sure.count == 1 && all.count == 1 && length(sure[0]) < 2 * 366 * 86_400
        return (isSure ? sure[0] : nil, all)
    }

    public static func sameName(_ a: String, _ b: String) -> Bool {
        func plain(_ text: String) -> String {
            text.replacingOccurrences(of: #"\([^)]*\)"#, with: "", options: .regularExpression).filter { !$0.isWhitespace }.lowercased()
        }
        let a = plain(a), b = plain(b)
        guard min(a.count, b.count) >= 3 else { return !a.isEmpty && a == b }
        return a.contains(b) || b.contains(a)
    }

    /// "20250616" 또는 "2025-06-16T00:00:00Z"를 UTC 자정으로
    static func date(_ text: String) -> Date? {
        let digits = text.prefix(10).filter(\.isNumber)
        guard digits.count == 8, let number = Int(digits) else { return nil }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone("UTC")
        let parts = DateComponents(year: number / 10_000, month: number / 100 % 100, day: number % 100)
        guard parts.isValidDate(in: calendar) else { return nil }
        return calendar.date(from: parts)
    }
}

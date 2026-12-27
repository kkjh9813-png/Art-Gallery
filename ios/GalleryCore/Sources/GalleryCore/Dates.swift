import Foundation

public func zone(_ id: String?) -> TimeZone { id.flatMap(TimeZone.init(identifier:)) ?? .current }

/// 현지 날짜 'YYYY-MM-DD'. 묶고 정렬할 때 씁니다.
public func dayKey(_ date: Date, timeZoneID: String?) -> String {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = zone(timeZoneID)
    let c = calendar.dateComponents([.year, .month, .day], from: date)
    return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
}

/// 사람이 읽는 날짜와 시각. 찍은 곳의 현지 시각으로 보여 줍니다.
public enum DateText {
    public static func day(_ date: Date?, timeZoneID: String?) -> String { text(date, "y년 M월 d일 (E)", timeZoneID) }
    public static func dayTime(_ date: Date?, timeZoneID: String?) -> String { text(date, "y년 M월 d일 (E) a h:mm", timeZoneID) }
    public static func month(_ date: Date?, timeZoneID: String?) -> String { text(date, "y년 M월", timeZoneID) }

    /// 전시 기간. 전시 날짜는 시각이 없는 값이라 UTC 자정으로 저장합니다.
    public static func period(_ start: Date?, _ end: Date?) -> String {
        if start == nil && end == nil { return "" }
        let left = start.map { text($0, "y.MM.dd", "UTC") } ?? ""
        let right = end.map { text($0, "y.MM.dd", "UTC") } ?? ""
        return "\(left) – \(right)".trimmingCharacters(in: .whitespaces)
    }

    private static func text(_ date: Date?, _ format: String, _ timeZoneID: String?) -> String {
        guard let date else { return "날짜 모름" }
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "ko_KR")
        formatter.timeZone = zone(timeZoneID)
        formatter.dateFormat = format
        return formatter.string(from: date)
    }
}

/// 달력에서 고른 날짜(기기 시간대)를 UTC 자정으로 바꿉니다.
public func calendarDay(_ date: Date, from: TimeZone = .current, to: TimeZone = TimeZone(identifier: "UTC")!) -> Date {
    var source = Calendar(identifier: .gregorian)
    source.timeZone = from
    var target = Calendar(identifier: .gregorian)
    target.timeZone = to
    return target.date(from: source.dateComponents([.year, .month, .day], from: date)) ?? date
}

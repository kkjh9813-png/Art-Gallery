import Foundation

/// 분석이 끝난 사진 한 장(사진 파일이 아니라 정보만)
public struct ScannedPhoto: Hashable, Sendable, Identifiable {
    public var id: String
    public var takenAt: Date
    public var coordinate: Coordinate?
    public var kind: PhotoKind
    public var looksLikeArt: Bool
    public init(id: String, takenAt: Date, coordinate: Coordinate?, kind: PhotoKind, looksLikeArt: Bool) {
        self.id = id
        self.takenAt = takenAt
        self.coordinate = coordinate
        self.kind = kind
        self.looksLikeArt = looksLikeArt
    }
}

/// "이날 이 미술관에 다녀오신 것 같아요"라는 제안
public struct VisitSuggestion: Hashable, Sendable, Identifiable {
    public var museum: Museum?
    public var photos: [ScannedPhoto]
    public var id: String { photos.first?.id ?? "" }
    public var date: Date { photos.first?.takenAt ?? .distantPast }
    public var coordinate: Coordinate? { museum?.coordinate ?? photos.compactMap(\.coordinate).first }
}

/// 촬영 날짜와 GPS로 사진을 방문 단위로 묶는 규칙
public enum VisitPlanner {
    /// 위치 없는 사진은 이 시간 안에 찍은 미술관 사진이 있으면 같은 방문으로 봅니다.
    public static let borrowSeconds: TimeInterval = 90 * 60
    /// 미술관을 모를 때 이만큼 시간이 비면 다른 방문으로 봅니다.
    public static let gapSeconds: TimeInterval = 3 * 3600
    public static let sameSpotMeters = 500.0
    /// 명판은 작품과 이 시간 안에 찍었을 때만 명판으로 봅니다. 영수증·메뉴판·문서를 거릅니다.
    public static let labelSeconds: TimeInterval = 10 * 60

    public static func plan(_ photos: [ScannedPhoto], museums: [Museum]) -> [VisitSuggestion] {
        let sorted = exhibits(in: photos)

        // 1단계: 위치로 미술관을 찾습니다.
        var museumOf = sorted.map { photo in photo.coordinate.flatMap { nearestMuseum(to: $0, in: museums) } }

        // 2단계: 위치가 없는 작품·명판 사진은 가까운 시간의 사진에서 장소를 빌려 옵니다.
        let anchored = museumOf.indices.filter { museumOf[$0] != nil }
        for index in sorted.indices where sorted[index].coordinate == nil {
            if let nearest = closest(to: index, among: anchored, in: sorted), 
               abs(sorted[nearest].takenAt.timeIntervalSince(sorted[index].takenAt)) <= borrowSeconds {
                museumOf[index] = museumOf[nearest]
            }
        }

        // 3단계: 같은 미술관·같은 날(현지 날짜)은 한 방문입니다.
        var visits: [String: VisitSuggestion] = [:]
        var unknown: [ScannedPhoto] = []
        for (photo, museum) in zip(sorted, museumOf) {
            if let museum {
                let key = "\(museum.id)|\(dayKey(photo.takenAt, timeZoneID: museum.timeZoneID))"
                visits[key, default: VisitSuggestion(museum: museum, photos: [])].photos.append(photo)
            } else {
                unknown.append(photo)
            }
        }
        return (visits.values + groupUnknown(unknown)).sorted { $0.date > $1.date }
    }

    /// 아직 저장하지도 넘기지도 않은 방문만 남깁니다.
    /// 넘긴 방문은 통째로 기억합니다. 같은 날 같은 곳에서 찍은 사진이 나중에 더 발견돼도 다시 제안하지 않습니다.
    /// 일부를 저장한 방문은 새로 발견된 사진만 제안합니다.
    public static func pending(_ photos: [ScannedPhoto], saved: Set<String>, skipped: Set<String>, museums: [Museum]) -> [VisitSuggestion] {
        plan(photos, museums: museums).compactMap { visit in
            let ids = visit.photos.map(\.id)
            if !ids.contains(where: saved.contains), ids.contains(where: skipped.contains) { return nil }
            var left = visit
            left.photos = visit.photos.filter { !saved.contains($0.id) && !skipped.contains($0.id) }
            let arts = left.photos.filter { $0.looksLikeArt && $0.kind != .label }.count
            return arts >= (visit.museum == nil ? 2 : 1) ? left : nil
        }
    }

    /// 그림·전시물 사진과 그 곁에서 찍은 명판만 찍은 순서대로 남깁니다. 미술관 안에서 찍었어도 사람·음식·풍경 사진은 제안하지 않습니다.
    public static func exhibits(in photos: [ScannedPhoto]) -> [ScannedPhoto] {
        let sorted = photos.filter { $0.looksLikeArt || $0.kind == .label }.sorted { ($0.takenAt, $0.id) < ($1.takenAt, $1.id) }
        func isArt(_ photo: ScannedPhoto) -> Bool { photo.looksLikeArt && photo.kind != .label }
        var isNear = sorted.map(isArt), last: Date?
        for index in sorted.indices {
            if isArt(sorted[index]) { last = sorted[index].takenAt } else if let last, sorted[index].takenAt.timeIntervalSince(last) <= labelSeconds { isNear[index] = true }
        }
        last = nil
        for index in sorted.indices.reversed() {
            if isArt(sorted[index]) { last = sorted[index].takenAt } else if let last, last.timeIntervalSince(sorted[index].takenAt) <= labelSeconds { isNear[index] = true }
        }
        return zip(sorted, isNear).filter(\.1).map(\.0)
    }

    /// 목록에 없는 전시장: 시간과 장소가 이어지고 작품 사진이 2장 이상일 때만 제안합니다.
    private static func groupUnknown(_ photos: [ScannedPhoto]) -> [VisitSuggestion] {
        var groups: [[ScannedPhoto]] = []
        for photo in photos {
            if let last = groups.last?.last, photo.takenAt.timeIntervalSince(last.takenAt) <= gapSeconds,
               isSameSpot(photo, groups[groups.count - 1]) {
                groups[groups.count - 1].append(photo)
            } else {
                groups.append([photo])
            }
        }
        // 영수증·문서 사진만 모인 묶음이 걸러집니다.
        return groups
            .filter { group in group.filter { $0.looksLikeArt && $0.kind != .label }.count >= 2 }
            .map { VisitSuggestion(museum: nil, photos: $0) }
    }

    private static func isSameSpot(_ photo: ScannedPhoto, _ group: [ScannedPhoto]) -> Bool {
        guard let here = photo.coordinate, let there = group.last(where: { $0.coordinate != nil })?.coordinate else { return true }
        return here.meters(to: there) <= sameSpotMeters
    }

    private static func closest(to index: Int, among anchors: [Int], in photos: [ScannedPhoto]) -> Int? {
        // anchors는 시간순이므로 이진 탐색으로 앞뒤 한 장씩만 비교합니다.
        var low = 0, high = anchors.count
        while low < high {
            let middle = (low + high) / 2
            if anchors[middle] < index { low = middle + 1 } else { high = middle }
        }
        let time = photos[index].takenAt
        return [low - 1, low].filter(anchors.indices.contains).map { anchors[$0] }
            .min { abs(photos[$0].takenAt.timeIntervalSince(time)) < abs(photos[$1].takenAt.timeIntervalSince(time)) }
    }
}

/// 방문한 날이 전시 기간에 들어가는 전시회를 고릅니다. 둘 이상이면 고르지 않습니다.
public func exhibitionIndex(on date: Date, periods: [(start: Date?, end: Date?)], timeZoneID: String?) -> Int? {
    let day = dayKey(date, timeZoneID: timeZoneID)
    let matches = periods.indices.filter { index in
        guard let start = periods[index].start, let end = periods[index].end else { return false }
        return dayKey(start, timeZoneID: "UTC") <= day && day <= dayKey(end, timeZoneID: "UTC")
    }
    return matches.count == 1 ? matches[0] : nil
}

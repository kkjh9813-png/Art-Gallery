import Foundation

/// 한꺼번에 고른 사진을 장소와 날짜별로 나누기 위한 정보
public struct ImportPhoto: Sendable {
    public var id: UUID
    public var takenAt: Date?
    public var coordinate: Coordinate?
    public init(id: UUID, takenAt: Date?, coordinate: Coordinate?) {
        self.id = id
        self.takenAt = takenAt
        self.coordinate = coordinate
    }
}

public struct ImportGroup: Equatable, Sendable {
    public var museum: Museum?
    public var ids: [UUID]
}

/// 고른 사진을 모두 어딘가에 넣습니다(사용자가 직접 골랐으므로 빼는 사진이 없습니다).
/// - 같은 미술관·같은 날이면 한 묶음
/// - 위치 없는 사진은 90분 안에 찍은 사진의 장소를 따름
/// - 모르는 장소는 500m 넘게 떨어지거나 3시간 넘게 비면 다른 묶음
public func groupForImport(_ photos: [ImportPhoto], museums: [Museum]) -> [ImportGroup] {
    let dated = photos.filter { $0.takenAt != nil }.sorted { $0.takenAt! < $1.takenAt! }
    let located = dated.filter { $0.coordinate != nil }

    // 위치 없는 사진은 시간이 가장 가까운 사진의 위치를 빌립니다.
    func place(_ photo: ImportPhoto) -> Coordinate? {
        if let own = photo.coordinate { return own }
        guard let time = photo.takenAt else { return nil }
        let nearest = located.min { abs($0.takenAt!.timeIntervalSince(time)) < abs($1.takenAt!.timeIntervalSince(time)) }
        guard let nearest, abs(nearest.takenAt!.timeIntervalSince(time)) <= VisitPlanner.borrowSeconds else { return nil }
        return nearest.coordinate
    }

    struct Working { var museum: Museum?; var ids: [UUID]; var day: String; var last: Date?; var point: Coordinate? }
    var groups: [Working] = []
    for photo in dated {
        let time = photo.takenAt!, point = place(photo)
        let museum = point.flatMap { nearestMuseum(to: $0, in: museums) }
        let day = dayKey(time, timeZoneID: museum?.timeZoneID)
        let match = groups.lastIndex { group in
            if let museum { return group.museum?.id == museum.id && group.day == day }
            guard group.museum == nil, let last = group.last, time.timeIntervalSince(last) <= VisitPlanner.gapSeconds else { return false }
            guard let point, let there = group.point else { return true }
            return point.meters(to: there) <= VisitPlanner.sameSpotMeters
        }
        if let match {
            groups[match].ids.append(photo.id)
            groups[match].last = time
            groups[match].point = groups[match].point ?? point
        } else {
            groups.append(Working(museum: museum, ids: [photo.id], day: day, last: time, point: point))
        }
    }

    // 날짜가 없는 사진: 위치로 맞는 묶음을 찾고, 묶음이 하나뿐이면 거기에, 아니면 따로 둡니다.
    var leftover: [UUID] = []
    for photo in photos where photo.takenAt == nil {
        let museum = photo.coordinate.flatMap { nearestMuseum(to: $0, in: museums) }
        if let museum, let match = groups.firstIndex(where: { $0.museum?.id == museum.id }) {
            groups[match].ids.append(photo.id)
        } else if let museum {
            groups.append(Working(museum: museum, ids: [photo.id], day: "", last: nil, point: photo.coordinate))
        } else {
            leftover.append(photo.id)
        }
    }
    if !leftover.isEmpty {
        if groups.count == 1 { groups[0].ids += leftover } else { groups.append(Working(museum: nil, ids: leftover, day: "", last: nil, point: nil)) }
    }
    return groups.map { ImportGroup(museum: $0.museum, ids: $0.ids) }
}

// 고른 사진을 장소·날짜별 묶음으로 나누고, 묶음마다 장소와 전시회를 짐작합니다.
import Foundation
import GalleryCore
import SwiftData

struct DraftGroup: Identifiable {
    let id = UUID()
    var location = LocationChoice()
    var drafts: [DraftPhoto]

    var included: Int { drafts.filter(\.isIncluded).count }
    /// "상설"이거나 전시회 이름
    var kindName: String {
        switch location.show {
        case .none: "상설"
        case .existing(let id): location.registeredTitles[id] ?? "특별전"
        case .found(let show): show.title
        case .new: location.title.isEmpty ? "특별전" : location.title
        }
    }
    var title: String {
        let name = location.museum?.name ?? "장소 미정"
        guard let date = drafts.compactMap(\.takenAt).first else { return name }
        return "\(name) · \(location.museum == nil ? "" : kindName + " · ")\(DateText.day(date, timeZoneID: location.museum?.timeZoneID))"
    }
}

enum DraftGroups {
    @MainActor
    static func make(_ drafts: [DraftPhoto], in context: ModelContext) -> [DraftGroup] {
        let mine = ((try? context.fetch(FetchDescriptor<Place>())) ?? []).map(\.museum)
        let known = Set(mine.map(\.id))
        let museums = mine + MuseumDirectory.all.filter { !known.contains($0.id) }
        let byID = Dictionary(uniqueKeysWithValues: drafts.map { ($0.id, $0) })

        var groups: [DraftGroup] = []
        for found in groupForImport(drafts.map { ImportPhoto(id: $0.id, takenAt: $0.takenAt, coordinate: $0.coordinate) }, museums: museums) {
            let photos = found.ids.compactMap { byID[$0] }
            // 앱이 모르는 곳이면 비워 둡니다. 사진 위치는 사용자가 장소 고르기에서 버튼을 눌렀을 때만 밖으로 보냅니다.
            let date = photos.compactMap(\.takenAt).first
            groups.append(DraftGroup(location: LocationChoice(museum: found.museum, exhibition: exhibition(for: found.museum, on: date, in: context)), drafts: photos))
            groups[groups.count - 1].location.registeredTitles = Dictionary(registered(at: found.museum, in: context).map { ($0.uuid, $0.title) }, uniquingKeysWith: { a, _ in a })
        }
        return groups
    }

    /// 방문한 날에 열리던 전시회가 하나뿐이면 미리 골라 둡니다.
    @MainActor
    private static func exhibition(for museum: Museum?, on date: Date?, in context: ModelContext) -> Exhibition? {
        guard let museum, let date else { return nil }
        let shows = registered(at: museum, in: context)
        return exhibitionIndex(on: date, periods: shows.map { ($0.startDate, $0.endDate) }, timeZoneID: museum.timeZoneID).map { shows[$0] }
    }

    /// 이 장소에 등록해 둔 전시회
    @MainActor
    static func registered(at museum: Museum?, in context: ModelContext) -> [Exhibition] {
        guard let museum else { return [] }
        return ((try? context.fetch(FetchDescriptor<Exhibition>())) ?? []).filter { $0.place?.name == museum.name && $0.place?.city == museum.city }
    }

    // MARK: 손으로 고치기

    /// 이 사진부터 뒤를 새 묶음으로 나눕니다. 같은 미술관에서 다른 전시회를 이어 봤을 때 씁니다.
    static func split(_ groups: inout [DraftGroup], at photo: UUID) {
        guard let g = groups.firstIndex(where: { $0.drafts.contains { $0.id == photo } }),
              let p = groups[g].drafts.firstIndex(where: { $0.id == photo }), p > 0 else { return }
        var location = groups[g].location
        location.makePermanent()
        groups.insert(DraftGroup(location: location, drafts: Array(groups[g].drafts[p...])), at: g + 1)
        groups[g].drafts.removeSubrange(p...)
    }

    /// 사진 한 장을 다른 묶음으로 옮깁니다. target이 없으면 새 묶음을 만듭니다.
    static func move(_ groups: inout [DraftGroup], photo: UUID, to target: UUID?) {
        guard let g = groups.firstIndex(where: { $0.drafts.contains { $0.id == photo } }),
              let p = groups[g].drafts.firstIndex(where: { $0.id == photo }) else { return }
        let draft = groups[g].drafts.remove(at: p)
        if let target, let t = groups.firstIndex(where: { $0.id == target }) {
            groups[t].drafts.append(draft)
            groups[t].drafts.sort { ($0.takenAt ?? .distantFuture) < ($1.takenAt ?? .distantFuture) }
        } else {
            groups.insert(DraftGroup(drafts: [draft]), at: g + 1)
        }
        groups.removeAll { $0.drafts.isEmpty }
    }

    /// 고른 여러 장을 한꺼번에 옮깁니다. target이 없으면 같은 장소의 새 묶음 하나로 모읍니다.
    static func move(_ groups: inout [DraftGroup], photos: Set<UUID>, to target: UUID?) {
        guard let from = groups.firstIndex(where: { $0.drafts.contains { photos.contains($0.id) } }) else { return }
        var moved = groups.flatMap(\.drafts).filter { photos.contains($0.id) }
        for index in moved.indices { moved[index].needsCheck = false; moved[index].reason = "" }
        var location = groups[from].location
        location.makePermanent()
        for index in groups.indices { groups[index].drafts.removeAll { photos.contains($0.id) } }
        if let target, let index = groups.firstIndex(where: { $0.id == target }) {
            groups[index].drafts = (groups[index].drafts + moved).sorted { ($0.takenAt ?? .distantFuture) < ($1.takenAt ?? .distantFuture) }
        } else { groups.insert(DraftGroup(location: location, drafts: moved), at: from + 1) }
        groups.removeAll { $0.drafts.isEmpty }
    }

    static func mergeWithPrevious(_ groups: inout [DraftGroup], _ id: UUID) {
        guard let g = groups.firstIndex(where: { $0.id == id }), g > 0 else { return }
        groups[g - 1].drafts += groups[g].drafts
        groups.remove(at: g)
    }
}

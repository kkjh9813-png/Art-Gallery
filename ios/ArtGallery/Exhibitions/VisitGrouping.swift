// 포스터·입장권에서 읽은 전시회로 같은 날 같은 곳에서 찍은 사진을 묶습니다.
import Foundation
import GalleryCore
import SwiftData

extension DraftGroups {
    /// 한 묶음을 읽은 전시회에 맞춰 채우거나, 전시회가 여럿이면 찍은 순서대로 나눕니다.
    static func arrange(_ group: DraftGroup, by readings: [UUID: [PosterReading]]) -> [DraftGroup] {
        let all = PosterText.merge(group.drafts.compactMap { readings[$0.id] })
        guard !all.isEmpty else { return [group] }
        let sure = group.drafts.map { draft in readings[draft.id]?.first { $0.isSure } }
        let parts = PosterText.divide(sure)
        return parts.map { part in
            var made = parts.count == 1 ? group : DraftGroup(location: group.location, drafts: part.photos.map { group.drafts[$0] })
            made.location.posters = all
            if part.posters.count == 1 { made.location.use(part.posters[0]) } else if parts.count > 1 { made.location.show = .none }
            // 포스터는 작품이 아니므로 빼 둡니다. 저장하고 싶으면 화면에서 다시 켤 수 있습니다.
            if made.drafts.contains(where: { readings[$0.id]?.contains(where: \.isSure) != true }) {
                for index in made.drafts.indices where readings[made.drafts[index].id]?.contains(where: \.isSure) == true { made.drafts[index].isIncluded = false }
            }
            return made
        }
    }
}

extension Artwork {
    /// 같은 날 같은 곳에서 찍었고 아직 전시회가 정해지지 않은 다른 작품
    var sameVisitWithoutExhibition: [Artwork] {
        guard let place, let day else { return [] }
        return (place.artworks ?? []).filter { $0.uuid != uuid && $0.exhibition == nil && $0.day == day }
    }
}

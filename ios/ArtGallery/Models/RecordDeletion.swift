// 방문·전시회·미술관·작가별로 기록 지우기. 사진 보관함의 원본은 건드리지 않습니다.
import Foundation
import GalleryCore
import SwiftData

@MainActor
enum RecordDeletion {
    /// 지운 사진. 자동 찾기가 다시 제안하지 않게 하는 데 씁니다.
    struct Photo: Sendable {
        var id: String
        var takenAt: Date?
        var coordinate: Coordinate?
        var width: Int
        var height: Int
        var kindRaw: String
    }

    /// 작품을 지우고, 그 때문에 작품이 하나도 남지 않은 전시회와 장소도 목록에서 뺍니다(즐겨찾기는 남깁니다).
    /// - Parameters:
    ///   - exhibitions: 작품이 남아 있어도 지울 전시회. 남은 작품은 전시회 표시만 없어집니다.
    ///   - places: 작품이 남아 있어도 지울 장소. 남은 작품은 장소 표시만 없어집니다.
    static func delete(_ artworks: [Artwork], exhibitions: [Exhibition] = [], places: [Place] = [], in context: ModelContext) throws -> [Photo] {
        let photos = artworks.flatMap { artwork in
            (artwork.photos ?? []).compactMap { photo in
                photo.localID.map { Photo(id: $0, takenAt: photo.takenAt, coordinate: artwork.place?.coordinate, width: photo.width, height: photo.height, kindRaw: photo.kindRaw) }
            }
        }
        let gone = Set(artworks.map(\.uuid))
        func isEmpty(_ rest: [Artwork]?) -> Bool { (rest ?? []).allSatisfy { gone.contains($0.uuid) } }
        func unique<Item: PersistentModel>(_ items: [Item]) -> [Item] {
            var seen = Set<PersistentIdentifier>()
            return items.filter { seen.insert($0.persistentModelID).inserted }
        }
        let shows = unique(exhibitions + artworks.compactMap(\.exhibition).filter { !$0.isFavorite && isEmpty($0.artworks) })
        let goneShows = Set(shows.map(\.uuid))
        let spots = unique(places + artworks.compactMap(\.place).filter { place in
            !place.isFavorite && isEmpty(place.artworks) && (place.exhibitions ?? []).allSatisfy { goneShows.contains($0.uuid) }
        })
        let goneSpots = Set(spots.map(\.uuid))
        artworks.forEach(context.delete)
        for show in shows where show.place.map({ !goneSpots.contains($0.uuid) }) ?? true { context.delete(show) } // 장소를 지우면 그곳 전시회는 함께 지워집니다.
        spots.forEach(context.delete)
        do { try context.save() } catch { context.rollback(); throw error }
        return photos
    }
}

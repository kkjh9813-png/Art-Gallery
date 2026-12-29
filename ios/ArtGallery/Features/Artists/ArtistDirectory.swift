// 작가 이름의 여러 표기를 모아 두고, 작품을 작가별로 묶습니다.
import Foundation
import GalleryCore
import Observation

struct ArtistGroup: Identifiable {
    /// 작가를 모르면 빈칸
    let id: String
    let name: String
    /// 다른 표기(원어)
    let other: String
    let artworks: [Artwork]
}

@MainActor @Observable
final class ArtistDirectory {
    static let shared = ArtistDirectory()
    private(set) var book = ArtistBook()
    private var isLoading = false

    /// 다녀온 공개 미술관의 작가 목록과, 도감에서 찾은 작품의 작가 이름을 씁니다. 한 번 받은 것은 다시 받지 않습니다.
    func load(for artworks: [Artwork], catalog: ArtworkCatalog = .shared) async {
        guard !isLoading else { return }
        isLoading = true
        defer { isLoading = false }
        let ids = Array(Set(artworks.map(\.catalogID).filter { !$0.isEmpty }))
        var seen = Set<String>()
        let museums = artworks.compactMap { ArtworkCatalog.publicMuseum(near: $0.place?.coordinate) }.filter { seen.insert($0.id).inserted }
        var made = ArtistBook(await catalog.works(ids).map(\.artistNames))
        book = made
        for museum in museums {
            for artist in await catalog.artists(near: museum.coordinate) { made.add(artist.names) }
            if Task.isCancelled { break }
        }
        book = made
    }

    /// 작품이 많은 작가부터. 작가를 모르는 작품은 맨 뒤에 둡니다.
    func groups(_ artworks: [Artwork]) -> [ArtistGroup] {
        Dictionary(grouping: artworks) { book.id(of: $0.artist) }.map { id, list in
            let names = id.isEmpty ? ("작가를 모르는 작품", "") : book.names(of: list[0].artist)
            return ArtistGroup(id: id, name: names.0, other: names.1, artworks: list)
        }
        .sorted { a, b in
            if a.id.isEmpty != b.id.isEmpty { return b.id.isEmpty }
            return a.artworks.count != b.artworks.count ? a.artworks.count > b.artworks.count : a.name.localizedCompare(b.name) == .orderedAscending
        }
    }
}

// 작가 이름의 여러 표기를 모아 두고, "원어 (한국어)" 이름을 알려 주고, 작품을 작가별로 묶습니다.
import Foundation
import GalleryCore
import Observation

struct ArtistGroup: Identifiable {
    /// 작가를 모르면 빈칸
    let id: String
    let name: String
    let artworks: [Artwork]
}

@MainActor @Observable
final class ArtistDirectory {
    static let shared = ArtistDirectory()
    private(set) var book = ArtistBook() { didSet { fullNames = [:] } }
    @ObservationIgnored private var fullNames: [String: String] = [:]
    @ObservationIgnored private var isLoading = false
    @ObservationIgnored private var waiting: [Artwork]?

    /// 화면에 보여 줄 이름
    func fullName(_ artist: String) -> String {
        let book = book // 이름을 새로 받으면 화면도 다시 그리도록 늘 읽습니다.
        if let name = fullNames[artist] { return name }
        let name = book.fullName(of: artist)
        fullNames[artist] = name
        return name
    }

    /// 다녀온 공개 미술관의 작가 목록과, 도감에서 찾은 작품의 작가 이름을 씁니다. 한 번 받은 것은 다시 받지 않습니다.
    func load(for artworks: [Artwork], catalog: ArtworkCatalog = .shared) async {
        waiting = artworks
        guard !isLoading else { return }
        isLoading = true
        defer { isLoading = false }
        while let next = waiting {
            waiting = nil
            await read(next, from: catalog)
        }
    }

    private func read(_ artworks: [Artwork], from catalog: ArtworkCatalog) async {
        let artworks = artworks.filter { $0.modelContext != nil && !$0.artist.isEmpty }
        let ids = Array(Set(artworks.map(\.catalogID).filter { !$0.isEmpty })), written = Array(Set(artworks.map(\.artist)))
        var seen = Set<String>()
        let museums = artworks.compactMap { ArtworkCatalog.publicMuseum(near: $0.place?.coordinate) }.filter { seen.insert($0.id).inserted }
        let found = await catalog.works(ids).map(\.artistNames)
        if !found.isEmpty { book = await Self.make(found) }
        var artists: [CatalogArtist] = []
        for museum in museums { artists += await catalog.artists(near: museum.coordinate) }
        // 내 작품에 나온 작가만 원어 이름을 받습니다.
        let mine = await Self.matching(written, in: artists)
        let names = await catalog.names(of: mine)
        book = await Self.make(found + names.map(\.names) + artists.map(\.names))
    }

    // 이름이 수천 개일 수 있어 화면이 멈추지 않게 뒤에서 합니다.
    nonisolated private static func make(_ names: [[String]]) async -> ArtistBook { await Task.detached { ArtistBook(names) }.value }
    nonisolated private static func matching(_ written: [String], in artists: [CatalogArtist]) async -> [String] {
        await Task.detached {
            let book = ArtistBook(artists.map(\.names)), wanted = Set(written.map(book.id)).subtracting([""])
            var seen = Set<String>()
            return artists.filter { artist in artist.names.first.map { wanted.contains(book.id(of: $0)) } == true && seen.insert(artist.id).inserted }.map(\.id)
        }.value
    }

    /// 작품이 많은 작가부터. 작가를 모르는 작품은 맨 뒤에 둡니다.
    func groups(_ artworks: [Artwork]) -> [ArtistGroup] {
        Dictionary(grouping: artworks) { book.id(of: $0.artist) }.map { id, list in
            ArtistGroup(id: id, name: id.isEmpty ? "작가를 모르는 작품" : fullName(list[0].artist), artworks: list)
        }
        .sorted { a, b in
            if a.id.isEmpty != b.id.isEmpty { return b.id.isEmpty }
            return a.artworks.count != b.artworks.count ? a.artworks.count > b.artworks.count : a.name.localizedCompare(b.name) == .orderedAscending
        }
    }
}

extension Artwork {
    /// "원어 (한국어)" 작가 이름
    @MainActor var artistName: String { artist.isEmpty ? "" : ArtistDirectory.shared.fullName(artist) }
}

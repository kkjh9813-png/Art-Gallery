// 작가 한 사람의 화면: 짧은 소개와, 내가 본 작품을 미술관별로
import GalleryCore
import SwiftData
import SwiftUI

struct ArtistDetailView: View {
    /// 작품에 적힌 작가 이름. 빈칸이면 작가를 모르는 작품을 모아 보여 줍니다.
    let name: String
    @Query(sort: \Artwork.takenAt, order: .reverse) private var all: [Artwork]
    @Environment(\.dismiss) private var dismiss
    @State private var article: WikiArticle?
    @State private var deleting: DeleteRequest?
    private var directory: ArtistDirectory { .shared }

    var body: some View {
        let id = directory.book.id(of: name)
        let artworks = all.filter { directory.book.id(of: $0.artist) == id }
        let names = directory.book.names(of: name)
        let places = Dictionary(grouping: artworks) { $0.place?.name ?? "" }.sorted { ($0.value.count, $1.key) > ($1.value.count, $0.key) }
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                VStack(alignment: .leading, spacing: 4) {
                    if !id.isEmpty { Text(directory.fullName(name)).font(.title2.bold()).textSelection(.enabled) }
                    Text("작품 \(artworks.count)점").font(.subheadline)
                }
                if let article {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(WorkConfirmView.intro(article.summary))
                        Link("출처: 위키백과 (CC BY-SA)", destination: article.url).font(.caption)
                    }
                }
                ForEach(places, id: \.key) { place, list in
                    VStack(alignment: .leading, spacing: 10) {
                        Text("\(place.isEmpty ? "장소 미정" : place) · \(list.count)점").font(.headline)
                        ArtworkGrid(artworks: list)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading).padding()
        }
        .navigationTitle(id.isEmpty ? "작가를 모르는 작품" : names.main).navigationBarTitleDisplayMode(.inline)
        .toolbar {
            Menu {
                Button("작품 모두 지우기", systemImage: "trash", role: .destructive) { deleting = DeleteRequest(title: "이 작가의 작품을", artworks: artworks) }
            } label: { Image(systemName: "ellipsis.circle") }
            .accessibilityLabel("더 보기").disabled(artworks.isEmpty)
        }
        .deleteRecords($deleting) { dismiss() }
        .task {
            await directory.load(for: all)
            // 도감에서 찾은 작품이 있을 때만 소개를 가져옵니다. 이름만으로는 다른 사람의 글일 수 있습니다.
            let known = all.filter { !$0.catalogID.isEmpty && directory.book.id(of: $0.artist) == directory.book.id(of: name) }
            guard article == nil, !directory.book.id(of: name).isEmpty, let work = await ArtworkCatalog.shared.works(Array(known.prefix(1).map(\.catalogID))).first,
                  work.artistNames.contains(where: { directory.book.id(of: $0) == directory.book.id(of: name) }) else { return }
            article = await WikipediaClient.page(work.artistArticle, language: work.artistLanguage)
        }
    }
}

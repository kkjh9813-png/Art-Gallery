// 작품 화면: 전체 작품 + 검색 + 필터
import GalleryCore
import SwiftData
import SwiftUI

struct LibraryView: View {
    @Environment(ArtworkWriter.self) private var writer
    let openDiscover: () -> Void
    @Query(sort: \Artwork.takenAt, order: .reverse) private var artworks: [Artwork]
    @State private var filter = ArtworkFilter()
    @State private var isFiltering = false
    @State private var path: [Route] = []

    private var found: [Artwork] { artworks.filter { artwork in
        var facts = artwork.facts
        if !filter.text.isEmpty { facts.searchText += " " + artwork.artistName } // 원어로도 한국어로도 찾습니다.
        return filter.matches(facts)
    } }

    private var untitled: [Artwork] { artworks.filter { $0.title.isEmpty && $0.about.isEmpty } }

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                if writer.isWorking {
                    HStack(spacing: 10) { ProgressView(); Text("작품 설명을 쓰고 있어요 (\(writer.done + 1)/\(writer.total))") }
                        .font(.subheadline).foregroundStyle(.secondary).padding(.top, 8)
                } else if !untitled.isEmpty {
                    Button { writer.enqueue(untitled, identify: true) } label: { Label("제목 없는 작품 \(untitled.count)점 알아보기", systemImage: "sparkles") }
                        .buttonStyle(.bordered).padding(.top, 8)
                }
                if !found.isEmpty { ArtworkGrid(artworks: found).padding() }
            }
            .overlay {
                if artworks.isEmpty {
                    ContentUnavailableView {
                        Label("아직 작품이 없어요", systemImage: "photo.artframe")
                    } description: {
                        Text("미술관에서 찍은 사진을 찾아 정리해 보세요.")
                    } actions: {
                        Button("사진 추가", action: openDiscover).buttonStyle(.borderedProminent)
                    }
                } else if found.isEmpty {
                    ContentUnavailableView {
                        Label("조건에 맞는 작품이 없어요", systemImage: "line.3.horizontal.decrease.circle")
                    } actions: {
                        Button("조건 모두 지우기") { filter = ArtworkFilter() }
                    }
                }
            }
            .navigationTitle("내 작품")
            .searchable(text: $filter.text, placement: .navigationBarDrawer(displayMode: .always), prompt: "제목, 작가, 명판 내용")
            .toolbar {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    FavoriteButton(isOn: $filter.favoritesOnly).accessibilityLabel("즐겨찾기만 보기")
                    Button { isFiltering = true } label: {
                        Image(systemName: filter.activeCount > 0 ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease.circle")
                    }
                    .accessibilityLabel(filter.activeCount > 0 ? "필터 \(filter.activeCount)개 적용됨" : "필터")
                }
            }
            .sheet(isPresented: $isFiltering) { FilterView(filter: $filter) }
            .task(id: artworks.map { $0.catalogID + $0.artist }) { await ArtistDirectory.shared.load(for: artworks) }
            .galleryDestinations()
            .onAppear { if DemoData.opensDetail, path.isEmpty, let last = artworks.last { path = [.artwork(last)] } }
        }
    }
}

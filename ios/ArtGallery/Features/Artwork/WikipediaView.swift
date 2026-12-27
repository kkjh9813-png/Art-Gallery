// 위키백과에서 배경 설명을 골라 넣기
import GalleryCore
import SwiftUI

struct WikipediaView: View {
    let artwork: Artwork
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @State private var articles: [WikiArticle] = []
    @State private var state = "검색어를 확인하고 찾기를 눌러 주세요."
    @State private var isSearching = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    TextField("작품 제목과 작가", text: $query).onSubmit { Task { await search() } }
                    Button("찾기") { Task { await search() } }.disabled(isSearching || query.trimmingCharacters(in: .whitespaces).isEmpty)
                } footer: { Text("위 검색어만 위키백과로 보냅니다. 사진과 위치는 보내지 않습니다.") }
                if isSearching { ProgressView() } else if articles.isEmpty { Text(state).foregroundStyle(.secondary) }
                ForEach(articles) { article in
                    Section(article.title) {
                        Text(article.summary).lineLimit(8)
                        Button("배경 이야기로 넣기") {
                            artwork.background = article.summary
                            artwork.backgroundSource = article.url.absoluteString
                            dismiss()
                        }
                    }
                }
            }
            .navigationTitle("위키백과").navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("닫기") { dismiss() } }
            .onAppear { if query.isEmpty { query = [artwork.title, artwork.artist].filter { !$0.isEmpty }.joined(separator: " ") } }
        }
    }

    private func search() async {
        isSearching = true
        defer { isSearching = false }
        articles = []
        do {
            articles = try await WikipediaClient.search(query)
            state = "찾은 문서가 없어요. 작가 이름만으로 찾아보세요."
        } catch {
            state = "위키백과에 연결하지 못했어요. 인터넷 연결을 확인해 주세요."
        }
    }
}

// 방문 한 번의 화면
import SwiftData
import SwiftUI

struct VisitDetailView: View {
    let visit: Visit
    @Environment(\.dismiss) private var dismiss
    @State private var isSplitting = false
    @State private var deleting: DeleteRequest?
    /// 이 화면을 연 뒤에 지운 작품은 뺍니다.
    private var artworks: [Artwork] { visit.artworks.filter { $0.modelContext != nil && !$0.isDeleted } }

    var body: some View {
        ScrollView { ArtworkGrid(artworks: artworks).padding() }
            .navigationTitle(visit.title)
            .toolbar {
                Menu {
                    if artworks.first?.exhibition != nil { Button("상설·특별전 나누기", systemImage: "rectangle.split.2x1") { isSplitting = true } }
                    Button("이 방문 지우기", systemImage: "trash", role: .destructive) { deleting = DeleteRequest(title: "이 방문을", artworks: artworks) }
                } label: { Image(systemName: "ellipsis.circle") }
                .accessibilityLabel("더 보기").disabled(artworks.isEmpty)
            }
            .sheet(isPresented: $isSplitting) { if let show = artworks.first?.exhibition { VisitSplitView(show: show) } }
            .deleteRecords($deleting) { dismiss() }
    }
}

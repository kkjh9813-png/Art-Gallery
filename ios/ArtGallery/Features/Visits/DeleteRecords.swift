// 지우기 전에 무엇이 지워지는지 묻는 창
import SwiftData
import SwiftUI

/// 지우려고 고른 것
struct DeleteRequest {
    var title: String
    var artworks: [Artwork]
    var exhibitions: [Exhibition] = []
    var places: [Place] = []
    /// 전시회·미술관이면 작품은 남기고 이름만 지울 수도 있습니다.
    var canKeepArtworks: Bool { (!exhibitions.isEmpty || !places.isEmpty) && !artworks.isEmpty }
}

extension View {
    func deleteRecords(_ request: Binding<DeleteRequest?>, onDone: @escaping () -> Void = {}) -> some View { modifier(DeleteRecords(request: request, onDone: onDone)) }
}

private struct DeleteRecords: ViewModifier {
    @Binding var request: DeleteRequest?
    let onDone: () -> Void
    @Environment(\.modelContext) private var context
    @Environment(LibraryScanner.self) private var scanner
    @State private var hasFailed = false

    func body(content: Content) -> some View {
        content
            .alert(request.map { "\($0.title) 지울까요?" } ?? "", isPresented: Binding(get: { request != nil }, set: { if !$0 { request = nil } }), presenting: request) { request in
                if request.canKeepArtworks { Button("이름만 지우고 작품은 남기기") { delete(request, artworks: []) } }
                Button(request.artworks.isEmpty ? "지우기" : "작품 \(request.artworks.count)점 지우기", role: .destructive) { delete(request, artworks: request.artworks) }
                Button("취소", role: .cancel) {}
            } message: { request in
                Text(request.artworks.isEmpty ? "작품이 없는 기록이에요." : (request.canKeepArtworks ? "작품까지 지우면 " : "") + "작품의 설명과 메모도 지워지고 되돌릴 수 없어요. 사진 보관함의 원본은 그대로 남아요.\n\n지운 사진은 다시 제안하지 않아요. 다시 넣으려면 설정의 「넘긴 제안 다시 보기」를 누르거나 직접 고르세요.")
            }
            .alert("지우지 못했어요. 저장 공간을 확인하고 다시 해 주세요.", isPresented: $hasFailed) { Button("확인") {} }
    }

    private func delete(_ request: DeleteRequest, artworks: [Artwork]) {
        do {
            let photos = try RecordDeletion.delete(artworks, exhibitions: request.exhibitions, places: request.places, in: context)
            Task { await scanner.forget(photos) }
            onDone()
        } catch { hasFailed = true }
    }
}

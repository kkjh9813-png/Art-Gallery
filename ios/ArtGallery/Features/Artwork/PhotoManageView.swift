// 사진 종류 바꾸기 · 다른 작품으로 옮기기 · 빼기
import GalleryCore
import SwiftData
import SwiftUI

struct PhotoManageView: View {
    @Bindable var photo: ArtPhoto
    /// 하나뿐인 사진을 빼면서 작품까지 지우겠다고 했을 때. 이 창이 닫힌 뒤 작품 화면이 지웁니다.
    let onDeleteArtwork: () -> Void
    @Query(sort: \Artwork.takenAt, order: .reverse) private var artworks: [Artwork]
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(LibraryScanner.self) private var scanner
    @State private var isAsking = false
    @State private var hasFailed = false
    private var isLast: Bool { (photo.artwork?.photos ?? []).count <= 1 }

    private var others: [Artwork] {
        let day = photo.artwork?.day
        let list = artworks.filter { $0.uuid != photo.artwork?.uuid }
        return list.filter { $0.day == day } + list.filter { $0.day != day }.prefix(50) // 같은 날 작품이 먼저
    }

    var body: some View {
        NavigationStack {
            Form {
                Section { Text(PhotoAvailability.of(photo).message).foregroundStyle(.secondary) }
                Picker("종류", selection: $photo.kind) { ForEach(PhotoKind.allCases) { Text($0.name).tag($0) } }.pickerStyle(.segmented)
                Section {
                    Menu("다른 작품으로 옮기기") { ForEach(others) { target in Button(target.displayTitle) { photo.artwork = target; close() } } }.disabled(others.isEmpty)
                    Button("이 작품에서 빼기", role: .destructive) { if isLast { isAsking = true } else { remove() } }
                } footer: { Text("사진 보관함의 원본은 지워지지 않습니다. 뺀 사진은 다시 제안하지 않습니다.") }
            }
            .navigationTitle("사진 관리").navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("완료", action: close) }
            .alert("이 작품의 하나뿐인 사진이에요. 작품도 지울까요?", isPresented: $isAsking) {
                Button("작품까지 지우기", role: .destructive) { onDeleteArtwork(); dismiss() }
                Button("사진만 빼기") { remove() }
                Button("취소", role: .cancel) {}
            } message: { Text("작품까지 지우면 설명과 메모도 지워지고 되돌릴 수 없어요.") }
            .alert("사진을 빼지 못했어요. 저장 공간을 확인하고 다시 해 주세요.", isPresented: $hasFailed) { Button("확인") {} }
        }
        .presentationDetents([.medium, .large])
    }

    private func remove() {
        do {
            let removed = try RecordDeletion.remove(photo, in: context)
            Task { await scanner.forget(removed) }
            dismiss()
        } catch { hasFailed = true }
    }

    private func close() { try? context.save(); dismiss() }
}

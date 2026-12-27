// 사진 종류 바꾸기 · 다른 작품으로 옮기기 · 빼기
import GalleryCore
import SwiftData
import SwiftUI

struct PhotoManageView: View {
    @Bindable var photo: ArtPhoto
    @Query(sort: \Artwork.takenAt, order: .reverse) private var artworks: [Artwork]
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss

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
                    Button("이 작품에서 빼기", role: .destructive) { context.delete(photo); close() }
                } footer: { Text("사진 보관함의 원본은 지워지지 않습니다.") }
            }
            .navigationTitle("사진 관리").navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("완료", action: close) }
        }
        .presentationDetents([.medium, .large])
    }

    private func close() { try? context.save(); dismiss() }
}

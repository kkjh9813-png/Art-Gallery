// 확인 화면의 사진 한 줄: 넣기/빼기, 종류, 찾은 작품
import GalleryCore
import SwiftUI

struct DraftRow<Move: View>: View {
    @Binding var draft: DraftPhoto
    let timeZoneID: String?
    @ViewBuilder let move: Move

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                SquarePreview(data: draft.preview).frame(width: 76).opacity(draft.isIncluded ? 1 : 0.35)
                VStack(alignment: .leading, spacing: 4) {
                    if draft.kind == .art { workMenu }
                    Text(DateText.dayTime(draft.takenAt, timeZoneID: timeZoneID)).font(.caption).foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Toggle("넣기", isOn: $draft.isIncluded).labelsHidden()
            }
            HStack {
                Picker("종류", selection: $draft.kind) { ForEach(PhotoKind.allCases) { Text($0.name).tag($0) } }
                    .pickerStyle(.segmented).disabled(!draft.isIncluded)
                move
            }
        }
        .buttonStyle(.borderless)
    }

    /// 도감에서 찾은 작품. 틀리면 다른 후보를 고르거나 비웁니다.
    @ViewBuilder private var workMenu: some View {
        if draft.candidates.isEmpty {
            Text("작품 제목은 명판에서 읽어요").font(.caption).foregroundStyle(.secondary)
        } else {
            Menu {
                ForEach(draft.candidates) { work in Button { draft.chosen = work } label: { Text(work.title); Text(work.isPart ? "그림의 일부 · " + work.caption : work.caption) } }
                Button("여기에 없어요") { draft.chosen = nil }
            } label: {
                VStack(alignment: .leading, spacing: 1) {
                    Text(draft.chosen?.title ?? "비슷한 작품 \(draft.candidates.count)개 보기").font(.subheadline.bold())
                    if let chosen = draft.chosen, !chosen.caption.isEmpty { Text(chosen.caption).font(.caption) }
                    if draft.chosen?.isPart == true { Text("이 그림의 일부를 찍은 사진 같아요").font(.caption).foregroundStyle(.secondary) }
                }
                .multilineTextAlignment(.leading).lineLimit(2)
            }
        }
    }
}

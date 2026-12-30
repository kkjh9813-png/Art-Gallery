// 확인 화면의 사진 한 줄: 넣기/빼기, 종류, 찾은 작품
import GalleryCore
import SwiftUI

struct DraftRow<Move: View>: View {
    @Binding var draft: DraftPhoto
    let timeZoneID: String?
    /// 작품 확인·바꾸기 화면을 엽니다.
    let onFind: () -> Void
    /// 비슷한 그림 하나의 확인 화면을 바로 엽니다.
    let onOpen: (CatalogWork) -> Void
    @ViewBuilder let move: Move

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                SquarePreview(data: draft.preview).frame(width: 76).opacity(draft.isIncluded ? 1 : 0.35)
                VStack(alignment: .leading, spacing: 4) {
                    if draft.kind == .art { work }
                    Text(DateText.dayTime(draft.takenAt, timeZoneID: timeZoneID)).font(.caption).foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Toggle("넣기", isOn: $draft.isIncluded).labelsHidden()
            }
            if draft.kind == .art, draft.chosen == nil, draft.isIncluded, !draft.candidates.isEmpty { WorkStrip(works: Array(draft.candidates.prefix(4)), onOpen: onOpen) }
            if draft.needsCheck || !draft.reason.isEmpty {
                HStack {
                    SplitReason(reason: draft.reason, needsCheck: draft.needsCheck)
                    if draft.needsCheck { Spacer(); Button("맞아요") { draft.needsCheck = false }.font(.caption.bold()) }
                }
            }
            HStack {
                Picker("종류", selection: $draft.kind) { ForEach(PhotoKind.allCases) { Text($0.name).tag($0) } }
                    .pickerStyle(.segmented).disabled(!draft.isIncluded)
                move
            }
        }
        .buttonStyle(.borderless)
    }

    /// 도감에서 찾은 작품. 누르면 그림과 설명을 보고 확인하거나 바꿉니다.
    private var work: some View {
        Button(action: onFind) {
            VStack(alignment: .leading, spacing: 2) {
                if let chosen = draft.chosen {
                    Text(chosen.fullTitle).font(.subheadline.bold())
                    if !chosen.caption.isEmpty { Text(chosen.caption).font(.caption) }
                    if chosen.isPart { Text("이 그림의 일부를 찍은 사진 같아요").font(.caption).foregroundStyle(.secondary) }
                    Text(draft.isConfirmed ? "확인했어요 · 바꾸기" : "자동으로 찾았어요 · 확인하기").font(.caption)
                } else {
                    Text(draft.candidates.isEmpty ? "작품 찾기" : "이 그림이거나 그 일부인가요?").font(.subheadline.bold())
                    Text(draft.isMissingDetails ? "작품 정보를 받지 못했어요. 눌러서 다시 찾아보세요." : draft.candidates.isEmpty ? "명판이 있으면 제목은 저장할 때 읽어요" : "그림을 누르면 확인하고, 여기를 누르면 더 찾아봐요").font(.caption).foregroundStyle(.secondary)
                }
            }
            .multilineTextAlignment(.leading).lineLimit(3)
        }
    }
}

// 사진 위에 작게 얹는 전시회 이름. 보여 주기만 하고 원본 사진은 바꾸지 않습니다.
import SwiftUI

struct ExhibitionCaption: View {
    let exhibition: Exhibition?
    @AppStorage(SettingKey.showExhibition) private var isOn = true

    var body: some View {
        if isOn, let title = exhibition?.title, !title.isEmpty {
            Text(title).font(.caption2.bold()).lineLimit(1)
                .padding(.horizontal, 6).padding(.vertical, 3)
                .background(.black.opacity(0.65), in: .rect(cornerRadius: 3)).foregroundStyle(.white)
                .accessibilityLabel("전시회 \(title)")
        }
    }
}

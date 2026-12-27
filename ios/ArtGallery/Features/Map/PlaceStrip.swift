// 지도 아래의 장소 목록. 미술관이나 전시회를 누르면 지도가 그곳으로 옮겨 갑니다.
import SwiftUI

struct PlaceStrip: View {
    let pins: [Pin]
    let selected: String?
    let showAll: () -> Void
    let go: (Pin) -> Void

    var body: some View {
        ScrollView(.horizontal) {
            LazyHStack(spacing: 10) {
                Button(action: showAll) { Label("모두 보기", systemImage: "globe.asia.australia") }.buttonStyle(.borderedProminent)
                ForEach(pins) { pin in
                    Button { go(pin) } label: { card(pin) }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(pin.id == selected ? .isSelected : [])
                }
            }
            .padding(.horizontal, 12).padding(.vertical, 8)
        }
        .scrollIndicators(.hidden)
        .frame(height: 76)
        .background(.regularMaterial)
    }

    private func card(_ pin: Pin) -> some View {
        HStack(spacing: 8) {
            SquarePreview(data: pin.preview).frame(width: 44).clipShape(.rect(cornerRadius: 5))
            VStack(alignment: .leading, spacing: 2) {
                Text(pin.title).font(.subheadline.bold()).lineLimit(1)
                Text(pin.note).font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            .frame(maxWidth: 190, alignment: .leading)
        }
        .padding(8)
        .background(.background, in: .rect(cornerRadius: 10))
        .overlay { RoundedRectangle(cornerRadius: 10).strokeBorder(pin.id == selected ? Theme.accent : Color.clear, lineWidth: 2) }
        .contentShape(.rect)
    }
}

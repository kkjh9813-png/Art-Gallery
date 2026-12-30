// 색과 여러 화면에서 함께 쓰는 작은 부품
import GalleryCore
import SwiftUI

enum Theme {
    static let accent = Color(uiColor: UIColor { $0.userInterfaceStyle == .dark
        ? UIColor(red: 0.50, green: 0.77, blue: 0.70, alpha: 1) : UIColor(red: 0.12, green: 0.35, blue: 0.31, alpha: 1) })
}

/// 저장해 둔 미리보기를 보여 줍니다. 원본이 지워져도 보입니다.
struct PreviewImage: View {
    let data: Data?
    var body: some View {
        if let data, let image = UIImage(data: data) {
            Image(uiImage: image).resizable()
        } else {
            Rectangle().fill(.quaternary).overlay { Image(systemName: "photo").foregroundStyle(.secondary) }
        }
    }
}

struct SquarePreview: View {
    let data: Data?
    @State private var image: UIImage?
    var body: some View {
        Color.clear.aspectRatio(1, contentMode: .fit)
            .overlay {
                if let image { Image(uiImage: image).resizable().scaledToFill() } else { Rectangle().fill(.quaternary) }
            }
            .clipped()
            .task(id: data) { image = await Self.thumbnail(data) }
    }

    /// 목록이 부드럽게 움직이도록 작은 그림을 뒤에서 만듭니다.
    private static func thumbnail(_ data: Data?) async -> UIImage? {
        guard let data else { return nil }
        return await Task.detached(priority: .userInitiated) {
            guard let image = UIImage(data: data) else { return nil }
            let scale = min(1, 480 / min(image.size.width, image.size.height))
            return image.preparingThumbnail(of: CGSize(width: image.size.width * scale, height: image.size.height * scale))
        }.value
    }
}

struct ArtworkTile: View {
    let artwork: Artwork
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            SquarePreview(data: artwork.cover?.preview)
                .overlay(alignment: .bottom) {
                    HStack(alignment: .bottom) {
                        ExhibitionCaption(exhibition: artwork.exhibition)
                        Spacer(minLength: 4)
                        if artwork.sortedPhotos.contains(where: { $0.kind == .label }) {
                            Text("명판").font(.caption2).fixedSize().padding(.horizontal, 6).padding(.vertical, 2)
                                .background(.black.opacity(0.7), in: .rect(cornerRadius: 3)).foregroundStyle(.white)
                        }
                    }
                    .padding(6)
                }
                .overlay(alignment: .topTrailing) {
                    if artwork.isFavorite { Image(systemName: "heart.fill").foregroundStyle(.white).shadow(radius: 3).padding(8) }
                }
            Text(artwork.displayTitle).font(.subheadline.bold()).lineLimit(2)
            if !artwork.artist.isEmpty { Text(artwork.artistName).font(.caption).foregroundStyle(.secondary).lineLimit(2) }
            Text(DateText.day(artwork.takenAt, timeZoneID: artwork.place?.timeZoneID)).font(.caption).foregroundStyle(.secondary)
        }
        .multilineTextAlignment(.leading)
        .accessibilityElement(children: .combine)
    }
}

struct ArtworkGrid: View {
    let artworks: [Artwork]
    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 14, alignment: .top)], spacing: 20) {
            ForEach(artworks) { artwork in
                NavigationLink(value: Route.artwork(artwork)) { ArtworkTile(artwork: artwork) }.buttonStyle(.plain)
            }
        }
    }
}

struct FavoriteButton: View {
    @Binding var isOn: Bool
    var body: some View {
        Button { isOn.toggle() } label: { Image(systemName: isOn ? "heart.fill" : "heart") }
            .accessibilityLabel(isOn ? "즐겨찾기 해제" : "즐겨찾기")
    }
}

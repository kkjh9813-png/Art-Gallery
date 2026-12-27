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
    var body: some View {
        Color.clear.aspectRatio(1, contentMode: .fit)
            .overlay { PreviewImage(data: data).scaledToFill() }
            .clipped()
    }
}

struct ArtworkTile: View {
    let artwork: Artwork
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            SquarePreview(data: artwork.cover?.preview)
                .overlay(alignment: .bottomTrailing) {
                    if artwork.sortedPhotos.contains(where: { $0.kind == .label }) {
                        Text("명판").font(.caption2).padding(.horizontal, 6).padding(.vertical, 2)
                            .background(.black.opacity(0.7), in: .rect(cornerRadius: 3)).foregroundStyle(.white).padding(6)
                    }
                }
                .overlay(alignment: .topTrailing) {
                    if artwork.isFavorite { Image(systemName: "heart.fill").foregroundStyle(.white).shadow(radius: 3).padding(8) }
                }
            Text(artwork.displayTitle).font(.subheadline.bold()).lineLimit(2)
            if !artwork.artist.isEmpty { Text(artwork.artist).font(.caption).foregroundStyle(.secondary).lineLimit(1) }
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
                NavigationLink(value: artwork) { ArtworkTile(artwork: artwork) }.buttonStyle(.plain)
            }
        }
    }
}

extension View {
    /// 작품·장소·전시회를 누르면 가는 곳
    func galleryDestinations() -> some View {
        navigationDestination(for: Artwork.self) { ArtworkDetailView(artwork: $0) }
            .navigationDestination(for: Place.self) { PlaceDetailView(place: $0) }
            .navigationDestination(for: Exhibition.self) { ExhibitionDetailView(exhibition: $0) }
    }
}

struct FavoriteButton: View {
    @Binding var isOn: Bool
    var body: some View {
        Button { isOn.toggle() } label: { Image(systemName: isOn ? "heart.fill" : "heart") }
            .accessibilityLabel(isOn ? "즐겨찾기 해제" : "즐겨찾기")
    }
}

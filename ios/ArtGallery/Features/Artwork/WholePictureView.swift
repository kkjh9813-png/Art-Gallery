// 그림의 일부만 찍은 사진일 때, 도감에서 찾은 전체 그림을 함께 보여 줍니다.
import SwiftUI

struct WholePictureView: View {
    let artwork: Artwork

    var body: some View {
        if artwork.isPart, let picture = artwork.wholePicture {
            VStack(alignment: .leading, spacing: 8) {
                Text("전체 그림").font(.headline)
                PreviewImage(data: picture).scaledToFit().frame(maxWidth: .infinity, maxHeight: 260)
                Text("내 사진은 이 그림의 일부로 보여요. 틀릴 수 있어요.").font(.caption).foregroundStyle(.secondary)
                if let url = URL(string: "https://www.wikidata.org/wiki/\(artwork.catalogID)") { Link("그림 출처: 위키미디어 공용", destination: url).font(.caption) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

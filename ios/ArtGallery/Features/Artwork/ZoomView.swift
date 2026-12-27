// 사진 크게 보기. 원본이 있으면 원본을, 없으면 저장해 둔 미리보기를 보여 줍니다.
import SwiftUI

struct ZoomView: View {
    let photo: ArtPhoto
    @Environment(\.dismiss) private var dismiss
    @State private var original: UIImage?
    @State private var notice: String?

    var body: some View {
        NavigationStack {
            Group {
                if let image = original ?? photo.preview.flatMap(UIImage.init(data:)) { ZoomableImage(image: image) } else { Text("사진을 볼 수 없습니다.") }
            }
            .ignoresSafeArea(edges: .bottom)
            .background(.black)
            .overlay(alignment: .bottom) {
                if let notice { Text(notice).font(.footnote).padding(10).background(.regularMaterial, in: .rect(cornerRadius: 6)).padding() }
            }
            .toolbar { Button("닫기") { dismiss() } }
        }
        .task {
            guard let asset = AssetLoader.asset(photo.localID) else { notice = PhotoAvailability.of(photo).message; return }
            original = await AssetLoader.image(for: asset, maxPixels: 4096, network: true)
            if original == nil { notice = "원본이 iCloud에 있어 불러오지 못했어요. 미리보기를 보여 드립니다." }
        }
    }
}

struct ZoomableImage: UIViewRepresentable {
    let image: UIImage

    func makeUIView(context: Context) -> UIScrollView {
        let scroll = UIScrollView()
        scroll.delegate = context.coordinator
        scroll.maximumZoomScale = 8
        scroll.showsHorizontalScrollIndicator = false
        scroll.showsVerticalScrollIndicator = false
        let view = context.coordinator.view
        view.contentMode = .scaleAspectFit
        view.frame = scroll.bounds
        view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        scroll.addSubview(view)
        return scroll
    }
    func updateUIView(_ scroll: UIScrollView, context: Context) { context.coordinator.view.image = image }
    func makeCoordinator() -> Coordinator { Coordinator() }

    final class Coordinator: NSObject, UIScrollViewDelegate {
        let view = UIImageView()
        func viewForZooming(in scrollView: UIScrollView) -> UIView? { view }
    }
}

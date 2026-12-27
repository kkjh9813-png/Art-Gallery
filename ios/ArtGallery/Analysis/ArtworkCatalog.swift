// 앱에 든 작품 도감과 사진을 대조해 어떤 작품인지 찾습니다. 아이폰 안에서만 처리합니다.
import Foundation
import GalleryCore

actor ArtworkCatalog {
    static let shared = ArtworkCatalog()

    struct Found: Sendable {
        /// 확실할 때만 채웁니다.
        var best: CatalogWork?
        var candidates: [CatalogWork] = []
    }

    func identify(_ preview: Data) async -> Found { Found() }
}

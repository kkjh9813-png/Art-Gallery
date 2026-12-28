// 확인을 마친 사진을 작품으로 저장합니다. 제목은 명판 → 도감 순서로 채웁니다.
import Foundation
import GalleryCore
import SwiftData

extension PhotoImport {
    /// 묶음마다 작품 하나를 만들고 명판의 글로 제목·작가를 채웁니다.
    @MainActor @discardableResult
    static func save(_ drafts: [DraftPhoto], place: Place?, exhibition: Exhibition?, in context: ModelContext) async throws -> [Artwork] {
        var saved: [Artwork] = []
        for bundle in bundlePhotos(drafts.filter(\.isIncluded), kind: \.kind) {
            var texts: [String] = []
            for photo in bundle where photo.kind == .label { texts.append(await readText(photo)) }

            let main = bundle.first { $0.kind == .art } ?? bundle[0]
            var label = await OnDeviceWriter.parseLabel(texts.first ?? "")
            if texts.isEmpty, main.chosen == nil {
                // 명판을 따로 찍지 않았으면 작품 사진 안의 명판을 찾아봅니다. 작가나 재료까지 읽힐 때만 믿습니다.
                let text = await readText(main)
                let parsed = LabelParser.parse(text)
                if !parsed.title.isEmpty, !parsed.artist.isEmpty || !parsed.medium.isEmpty {
                    texts = [text]
                    label = parsed
                }
            }
            let artwork = Artwork(takenAt: main.takenAt, place: place, exhibition: exhibition)
            context.insert(artwork)
            for (order, draft) in bundle.enumerated() {
                let photo = ArtPhoto(draft: draft, order: order)
                context.insert(photo)
                photo.artwork = artwork
            }
            artwork.labelText = texts.filter { !$0.isEmpty }.joined(separator: "\n\n")
            artwork.fillEmpty(from: label) // 명판이 가장 정확하므로 먼저 채웁니다.
            if let work = main.chosen {
                if main.isConfirmed { artwork.replace(with: work) } else {
                    if work.isTitled(artwork.title) { artwork.title = "" } // 명판과 같은 작품이면 "원어 (한국어)" 제목을 씁니다.
                    artwork.fillEmpty(from: work)
                }
            }
            saved.append(artwork)
        }
        do {
            try context.save()
        } catch {
            saved.forEach(context.delete) // 다시 시도할 때 같은 작품이 두 번 들어가지 않게 되돌립니다.
            throw error
        }
        return saved
    }
}

// 저장한 작품의 설명을 뒤에서 하나씩 씁니다. 화면을 옮겨 다녀도 계속됩니다.
import Foundation
import GalleryCore
import Observation
import SwiftData

@MainActor @Observable
final class ArtworkWriter {
    private(set) var current: UUID?
    private(set) var total = 0
    private(set) var done = 0
    private var queue: [Artwork] = []

    var isWorking: Bool { current != nil }

    /// - Parameter identify: 도감에서 먼저 찾아볼지. 이미 저장한 작품을 다시 알아볼 때 씁니다.
    func enqueue(_ artworks: [Artwork], identify: Bool = false) {
        let waiting = Set(queue.map(\.uuid))
        let new = artworks.filter { !waiting.contains($0.uuid) && $0.uuid != current }
        queue += new
        total += new.count
        guard current == nil, !queue.isEmpty else { return }
        current = queue[0].uuid
        Task { await run(identify: identify) }
    }

    private func run(identify: Bool) async {
        while !queue.isEmpty {
            let artwork = queue.removeFirst()
            guard artwork.modelContext != nil, !artwork.isDeleted else { done += 1; continue }
            current = artwork.uuid
            await fill(artwork, identify: identify)
            done += 1
        }
        current = nil
        total = 0
        done = 0
    }

    private func fill(_ artwork: Artwork, identify: Bool) async {
        let preview = artwork.cover?.preview
        if identify, artwork.catalogID.isEmpty, artwork.title.isEmpty, let preview, let work = await ArtworkCatalog.shared.identify(preview).best {
            artwork.fillEmpty(from: work)
        }
        let facts = ArtworkSource(title: artwork.title, artist: artwork.artist, year: artwork.year, medium: artwork.medium, period: artwork.period,
                                  label: artwork.labelText, background: artwork.background)
        guard let guide = try? await OnDeviceWriter.write(facts, image: preview), artwork.modelContext != nil else { return }
        artwork.apply(guide)
        try? artwork.modelContext?.save()
    }
}

extension Artwork {
    /// 직접 쓴 글은 그대로 두고, 비어 있거나 자동으로 채운 글만 바꿉니다.
    func apply(_ guide: WrittenGuide) {
        if about.isEmpty || isAIWritten { about = guide.about }
        if features.isEmpty || isAIWritten { features = guide.features }
        if lookFor.isEmpty || isAIWritten { lookFor = guide.lookFor }
        isAIWritten = true
    }
}

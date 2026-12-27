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
    /// 확신하지 못해 사용자에게 물어볼 후보. 빈 목록이면 비슷한 작품을 찾지 못했다는 뜻입니다.
    private(set) var guesses: [UUID: [CatalogWork]] = [:]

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

    /// 후보 중 하나를 고르면 정보를 채우고 설명을 씁니다.
    func choose(_ work: CatalogWork, for artwork: Artwork) {
        guesses[artwork.uuid] = nil
        artwork.fillEmpty(from: work)
        try? artwork.modelContext?.save()
        enqueue([artwork])
    }

    /// 모든 기록을 지울 때 남은 일과 후보도 버립니다.
    func reset() {
        queue = []
        guesses = [:]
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
        if identify, artwork.catalogID.isEmpty, artwork.title.isEmpty, let preview {
            await ArtworkCatalog.shared.prepare(near: artwork.place?.coordinate)
            let found = await ArtworkCatalog.shared.identify(preview, strict: true)
            guard artwork.modelContext != nil else { return }
            if let work = found.best { artwork.fillEmpty(from: work) } else { guesses[artwork.uuid] = found.candidates }
        }
        if artwork.background.isEmpty, let article = await ArtworkCatalog.shared.article(id: artwork.catalogID, title: artwork.title, artist: artwork.artist),
           artwork.modelContext != nil, artwork.background.isEmpty {
            artwork.background = article.summary
            artwork.backgroundSource = article.url.absoluteString
        }
        guard artwork.modelContext != nil else { return } // 그사이 지워진 작품
        try? artwork.modelContext?.save()
        let facts = ArtworkSource(title: artwork.title, artist: artwork.artist, year: artwork.year, medium: artwork.medium, period: artwork.period,
                                  label: artwork.labelText, background: artwork.background)
        guard let guide = try? await OnDeviceWriter.write(facts, image: preview), artwork.modelContext != nil else { return }
        artwork.apply(guide)
        try? artwork.modelContext?.save()
    }
}

extension Artwork {
    /// 비어 있거나, 전에 자동으로 넣은 그대로인 글만 바꿉니다. 직접 쓰거나 고친 글은 항목마다 지킵니다.
    func apply(_ guide: WrittenGuide) {
        if about.isEmpty || about == autoAbout {
            about = guide.about
            autoAbout = guide.about
            isAIWritten = true
        }
        if features.isEmpty || features == autoFeatures {
            features = guide.features
            autoFeatures = guide.features
        }
        if lookFor.isEmpty || lookFor == autoLookFor {
            lookFor = guide.lookFor
            autoLookFor = guide.lookFor
        }
    }
}

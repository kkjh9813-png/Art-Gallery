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
    private struct Job { let artwork: Artwork; var identify: Bool }
    private var queue: [Job] = []
    private var isIdentifying = false
    /// 작품 정보를 받지 못해 나중에 다시 해야 하는 것
    private(set) var offline: Set<UUID> = []
    /// 확신하지 못해 사용자에게 물어볼 후보. 빈 목록이면 비슷한 작품을 찾지 못했다는 뜻입니다.
    private(set) var guesses: [UUID: [CatalogWork]] = [:]

    var isWorking: Bool { current != nil }

    /// - Parameter identify: 도감에서 먼저 찾아볼지. 이미 저장한 작품을 다시 알아볼 때 씁니다.
    func enqueue(_ artworks: [Artwork], identify: Bool = false) {
        for artwork in artworks {
            if let index = queue.firstIndex(where: { $0.artwork.uuid == artwork.uuid }) {
                if identify { queue[index].identify = true } // 이미 줄을 섰으면 할 일만 더합니다.
            } else if artwork.uuid != current || (identify && !isIdentifying) {
                queue.append(Job(artwork: artwork, identify: identify))
                total += 1
            }
        }
        guard current == nil, let first = queue.first else { return }
        current = first.artwork.uuid
        Task { await run() }
    }

    /// 어떤 작품인지 모르는 작품을 열었을 때, 이미 받아 둔 그림과 비교해 비슷한 것을 보여 줍니다. 제목은 바꾸지 않습니다.
    func suggest(for artwork: Artwork) async {
        guard artwork.catalogID.isEmpty, artwork.title.isEmpty, guesses[artwork.uuid] == nil, current != artwork.uuid, let preview = artwork.cover?.preview else { return }
        let id = artwork.uuid, found = await ArtworkCatalog.shared.identify(preview)
        if !found.candidates.isEmpty, guesses[id] == nil, artwork.modelContext != nil, artwork.catalogID.isEmpty { guesses[id] = found.candidates }
    }

    /// 후보 중 하나를 고르면 정보를 채우고 설명을 씁니다.
    func choose(_ work: CatalogWork, for artwork: Artwork) {
        guesses[artwork.uuid] = nil
        artwork.replace(with: work)
        try? artwork.modelContext?.save()
        enqueue([artwork])
    }

    /// 모든 기록을 지울 때 남은 일과 후보도 버립니다.
    func reset() {
        queue = []
        guesses = [:]
        offline = []
    }

    private func run() async {
        while !queue.isEmpty {
            let job = queue.removeFirst(), artwork = job.artwork
            guard artwork.modelContext != nil, !artwork.isDeleted else { done += 1; continue }
            current = artwork.uuid
            isIdentifying = job.identify
            await fill(artwork, identify: job.identify)
            done += 1
        }
        current = nil
        total = 0
        done = 0
    }

    private func fill(_ artwork: Artwork, identify: Bool) async {
        let preview = artwork.cover?.preview
        if identify, artwork.catalogID.isEmpty, let preview {
            await ArtworkCatalog.shared.prepare(near: artwork.place?.coordinate)
            let found = await ArtworkCatalog.shared.identify(preview, strict: true)
            guard artwork.modelContext != nil else { return }
            offline.remove(artwork.uuid)
            if let work = found.best, artwork.title.isEmpty || work.isTitled(artwork.title) {
                artwork.title = ""
                artwork.fillEmpty(from: work)
            } else if found.isMissingDetails { offline.insert(artwork.uuid) } else { guesses[artwork.uuid] = found.candidates }
        }
        if artwork.isPart, artwork.wholePicture == nil {
            let picture = await ArtworkCatalog.shared.wholePicture(of: artwork.catalogID, near: artwork.place?.coordinate)
            guard artwork.modelContext != nil else { return }
            artwork.wholePicture = picture
        }
        let article = await WikipediaClient.article(id: artwork.catalogID, title: artwork.title, artist: artwork.artist)
        guard artwork.modelContext != nil else { return } // 그사이 지워진 작품
        if let article, artwork.background.isEmpty {
            artwork.background = article.summary
            artwork.backgroundSource = article.url.absoluteString
        }
        try? artwork.modelContext?.save()
        await PartsFinder.fill(artwork, article: article?.url ?? URL(string: artwork.backgroundSource))
        guard artwork.modelContext != nil else { return }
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

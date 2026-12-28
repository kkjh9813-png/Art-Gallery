// 확인 화면을 준비합니다: 사진 읽기 → 종류 구분 → 장소별 묶기 → 전시회 찾기 → 어떤 작품인지 찾기 → 상설·특별전 나누기
import GalleryCore
import PhotosUI
import SwiftData
import SwiftUI

@MainActor
final class DraftLoader {
    /// 진행 상황(설명, 끝난 수, 전체 수)
    private let report: @MainActor (String, Int, Int) -> Void
    private(set) var failed = 0

    init(report: @escaping @MainActor (String, Int, Int) -> Void) { self.report = report }

    /// 화면을 닫아 중단되었거나 보여 줄 것이 없으면 nil
    func load(_ source: ReviewRequest.Source, in context: ModelContext) async -> [DraftGroup]? {
        var loaded: [DraftPhoto] = []
        switch source {
        case .ready(let drafts):
            loaded = drafts
            if drafts.isEmpty { report("어떤 작품인지 찾아보고 있어요", 2, 8); return nil }
        case .prepared(let groups): return groups
        case .suggestions(let suggestions):
            let photos = suggestions.flatMap(\.photos)
            for (index, photo) in photos.enumerated() {
                report("사진을 읽고 있어요", index, photos.count)
                if let asset = AssetLoader.asset(photo.id), let draft = await PhotoImport.draft(from: asset, kind: photo.kind) {
                    loaded.append(draft)
                } else { failed += 1 }
            }
        case .picked(let items):
            for (index, item) in items.enumerated() {
                report("사진을 읽고 있어요", index, items.count)
                if let draft = await PhotoImport.draft(from: item) { loaded.append(draft) } else { failed += 1 }
            }
        }
        loaded.sort { ($0.takenAt ?? .distantFuture) < ($1.takenAt ?? .distantFuture) }

        report("작품과 명판을 구분하고 있어요", 0, 0)
        let kinds = await PhotoImport.classify(loaded)
        for index in loaded.indices { loaded[index].kind = kinds[index] }

        report("어디서 찍었는지 정리하고 있어요", 0, 0)
        var made = DraftGroups.make(loaded, in: context)
        let finder = ExhibitionFinder()
        for g in made.indices where made[g].location.show == .none {
            guard let museum = made[g].location.museum, let date = made[g].drafts.compactMap(\.takenAt).first, finder.canSearch(museum) else { continue }
            report("이날 열린 전시회를 찾고 있어요", g, made.count)
            if let result = try? await finder.find(at: museum, on: date) { made[g].location.apply(result) }
        }
        var arranged: [DraftGroup] = [], lines: [UUID: [TextLine]] = [:], posters: [UUID: [PosterReading]] = [:]
        for (g, group) in made.enumerated() {
            guard let museum = group.location.museum else { arranged.append(group); continue } // 장소를 모르면 읽지 않습니다.
            report("명판과 포스터를 살펴보고 있어요", g, made.count)
            let texts = await PosterReader.lines(in: PosterReader.worthReading(group.drafts))
            lines.merge(texts) { a, _ in a }
            let readings = PosterReader.readings(from: texts, on: group.drafts.compactMap(\.takenAt).first, at: museum)
            posters.merge(readings) { a, _ in a }
            if case .existing = group.location.show { // 이미 등록해 둔 전시회를 골랐으면 포스터로 바꾸지 않고, 다녀왔다는 단서로만 씁니다.
                var group = group
                group.location.posters = PosterText.merge(group.drafts.compactMap { readings[$0.id] })
                arranged.append(group)
                continue
            }
            arranged += DraftGroups.arrange(group, by: readings)
        }
        made = arranged
        guard ArtworkCatalog.isOn else { return Task.isCancelled ? nil : made }

        var divided: [DraftGroup] = []
        for group in made {
            var group = group
            let museum = group.location.museum, catalog = ArtworkCatalog.shared
            let options = ShowOption.all(in: group.location, registered: DraftGroups.registered(at: museum, in: context), on: group.drafts.compactMap(\.takenAt).first)
            let name = ArtworkCatalog.publicMuseum(near: museum?.coordinate)?.name ?? "이름난"
            report("\(name) 작품 목록을 받고 있어요", 0, 0)
            var clues = options.isEmpty ? ShowClues(museum: museum) : await ShowClues.load(for: museum)
            await catalog.prepare(near: museum?.coordinate, artists: clues.artistIDs(in: options.map(\.reading.title))) { [report] done, total in
                report("\(name) 작품과 비교할 그림을 받고 있어요\n처음 한 번만 받으면 됩니다", done, total)
            }
            let arts = group.drafts.indices.filter { group.drafts[$0].kind == .art && group.drafts[$0].isIncluded }
            var near: [Int: [ArtworkCatalog.Near]] = [:]
            for (count, index) in arts.enumerated() {
                report("어떤 작품인지 찾아보고 있어요", count, arts.count)
                near[index] = await catalog.near(group.drafts[index].preview)
            }
            _ = await catalog.works(near.values.flatMap { $0.map(\.id) }) // 제목 등은 한꺼번에 받습니다.
            for (index, matches) in near {
                let found = await catalog.found(from: matches)
                group.drafts[index].candidates = found.candidates
                group.drafts[index].chosen = found.best
                group.drafts[index].isMissingDetails = found.isMissingDetails
            }
            guard !options.isEmpty else { divided.append(group); continue }
            report("상설 전시와 특별전을 나누고 있어요", 0, 0)
            clues.shown = await catalog.shown(group.drafts.compactMap { $0.chosen?.id }, in: options.map(\.id))
            divided += DraftGroups.divide(group, options: options, clues: clues, texts: lines.mapValues { $0.map(\.text).joined(separator: "\n") }, posters: posters)
        }
        made = DraftGroups.joinPermanent(divided)
        return Task.isCancelled ? nil : made
    }
}

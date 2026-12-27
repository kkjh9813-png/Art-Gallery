// 확인 화면을 준비합니다: 사진 읽기 → 종류 구분 → 장소별 묶기 → 전시회 찾기 → 어떤 작품인지 찾기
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
        var arranged: [DraftGroup] = []
        for (g, group) in made.enumerated() {
            // 이미 등록해 둔 전시회를 골랐거나 장소를 모르면 읽지 않습니다.
            if case .existing = group.location.show { arranged.append(group); continue }
            guard let museum = group.location.museum else { arranged.append(group); continue }
            report("포스터와 입장권을 살펴보고 있어요", g, made.count)
            arranged += DraftGroups.arrange(group, by: await PosterReader.read(PosterReader.worthReading(group.drafts), on: group.drafts.compactMap(\.takenAt).first, at: museum))
        }
        made = arranged
        if ArtworkCatalog.isOn {
            for g in made.indices {
                let name = ArtworkCatalog.publicMuseum(near: made[g].location.museum?.coordinate)?.name ?? "이름난"
                report("\(name) 작품 목록을 받고 있어요", 0, 0)
                await ArtworkCatalog.shared.prepare(near: made[g].location.museum?.coordinate) { [report] done, total in
                    report("\(name) 작품과 비교할 그림을 받고 있어요\n처음 한 번만 받으면 됩니다", done, total)
                }
                let arts = made[g].drafts.indices.filter { made[g].drafts[$0].kind == .art && made[g].drafts[$0].isIncluded }
                for (count, index) in arts.enumerated() {
                    report("어떤 작품인지 찾아보고 있어요", count, arts.count)
                    let found = await ArtworkCatalog.shared.identify(made[g].drafts[index].preview)
                    made[g].drafts[index].candidates = found.candidates
                    made[g].drafts[index].chosen = found.best
                }
            }
        }
        return Task.isCancelled ? nil : made
    }
}

// 예전에 "한국어 (영어)"로 저장한 제목을 "원어 (한국어)"로 한 번 바꿉니다. 직접 고친 제목은 그대로 둡니다.
import Foundation
import GalleryCore
import SwiftData

@MainActor
enum TitleUpdater {
    static func run(in context: ModelContext, catalog: ArtworkCatalog = .shared, defaults: UserDefaults = .standard) async {
        guard ArtworkCatalog.isOn, !defaults.bool(forKey: SettingKey.hasOriginalTitles) else { return }
        guard let artworks = try? context.fetch(FetchDescriptor<Artwork>(predicate: #Predicate { $0.catalogID != "" })) else { return }
        let works = Dictionary(await catalog.works(Array(Set(artworks.map(\.catalogID)))).map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        guard artworks.isEmpty || !works.isEmpty else { return } // 인터넷이 안 되면 다음에 합니다.
        for artwork in artworks where artwork.modelContext != nil && !artwork.isDeleted {
            if let work = works[artwork.catalogID], [work.formerTitle, work.title].contains(artwork.title) { artwork.title = work.fullTitle }
        }
        try? context.save()
        defaults.set(true, forKey: SettingKey.hasOriginalTitles)
    }
}

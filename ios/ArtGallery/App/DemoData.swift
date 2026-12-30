// 개발 중 화면을 확인하기 위한 가짜 자료. 배포용(Release) 앱에는 들어가지 않습니다.
import GalleryCore
import SwiftData
import SwiftUI

enum DemoData {
    #if DEBUG
    static var isRequested: Bool { CommandLine.arguments.contains("-demo") }
    /// 지도에서 장소를 누른 것처럼 옮겨 보기(-tab mapplace)
    static var opensMapPlace: Bool { UserDefaults.standard.string(forKey: "tab") == "mapplace" }
    static var opensDetail: Bool { UserDefaults.standard.string(forKey: "tab") == "detail" }
    /// 저장 전 확인 화면 시험용(-tab review)
    static var reviewDrafts: [DraftPhoto]? {
        let tab = UserDefaults.standard.string(forKey: "tab")
        if tab == "working" { return [] }
        guard tab == "review" else { return nil }
        let day = Date(timeIntervalSince1970: 1_754_742_720)
        let spots: [(Double, Coordinate?, UIColor)] = [(0, .init(latitude: 48.8602, longitude: 2.3268), .systemPink), (10, nil, .systemOrange), (2880, .init(latitude: 51.5076, longitude: -0.0994), .systemGreen)]
        return spots.enumerated().map { index, spot in
            let image = UIGraphicsImageRenderer(size: CGSize(width: 600, height: 500)).image { area in spot.2.setFill(); area.fill(CGRect(x: 0, y: 0, width: 600, height: 500)) }
            return DraftPhoto(assetID: "demo\(index)", takenAt: day.addingTimeInterval(spot.0 * 60), coordinate: spot.1, width: 600, height: 500, preview: image.jpegData(compressionQuality: 0.7)!)
        }
    }
    // 작품 확인과 상설·특별전 나누기 화면 시험용(-tab confirm, finder, split, divide)
    static let works: [CatalogWork] = {
        func make(_ id: String, _ title: String, _ original: String, _ artist: String, _ year: String, _ image: String, part: Bool = false) -> CatalogWork {
            var work = CatalogWork(id: id, title: title, originalTitle: original, artist: artist, year: year, medium: "캔버스에 유채", movement: "인상주의", collection: "오르세 미술관")
            work.image = image
            work.artistNative = artist.hasSuffix("고흐") ? "Vincent van Gogh" : "Auguste Renoir"
            work.isPart = part
            return work
        }
        return [make("Q683274", "물랭 드 라 갈레트의 무도회", "Bal du moulin de la Galette", "오귀스트 르누아르", "1876년", "Renoir, Pierre-Auguste - Dance at Le Moulin de la Galette, 1876.jpg", part: true),
                make("Q1118456", "그네", "La Balançoire", "오귀스트 르누아르", "1876년", "Swing-Renoir.jpeg"),
                make("Q45585", "별이 빛나는 밤", "De sterrennacht", "빈센트 반 고흐", "1889년", "Van Gogh - Starry Night - Google Art Project.jpg")]
    }()
    private static func picture(_ color: UIColor) -> Data {
        UIGraphicsImageRenderer(size: CGSize(width: 600, height: 500)).image { area in color.setFill(); area.fill(CGRect(x: 0, y: 0, width: 600, height: 500)) }.jpegData(compressionQuality: 0.7)!
    }
    static var reviewGroups: [DraftGroup]? {
        guard UserDefaults.standard.string(forKey: "tab") == "split" else { return nil }
        let day = Date(timeIntervalSince1970: 1_780_000_000), museum = MuseumDirectory.all.first { $0.name == "오르세 미술관" }!
        func draft(_ minutes: Double, _ color: UIColor, _ work: CatalogWork?, _ reason: String, check: Bool = false) -> DraftPhoto {
            var draft = DraftPhoto(assetID: nil, takenAt: day.addingTimeInterval(minutes * 60), coordinate: museum.coordinate, width: 600, height: 500, preview: picture(color))
            draft.chosen = work
            draft.reason = reason
            draft.needsCheck = check
            if work == nil { draft.candidates = works }
            return draft
        }
        var special = LocationChoice(museum: museum)
        special.found = [FoundExhibition(title: "Renoir et l'amour", start: day.addingTimeInterval(-86_400 * 60), end: day.addingTimeInterval(86_400 * 60), place: museum.name)]
        special.show = .found(special.found[0])
        var permanent = special
        permanent.makePermanent()
        return [DraftGroup(location: special, drafts: [draft(0, .systemOrange, nil, "앞뒤에 찍은 사진을 따라 나눔", check: true), draft(3, .systemPink, works[0], "전시회 이름에 있는 작가의 작품")]),
                DraftGroup(location: permanent, drafts: [draft(40, .systemIndigo, works[2], "전시회 이름에 없는 작가의 작품")])]
    }
    static var opensSheet: Bool { isRequested && ["confirm", "finder", "divide", "artist"].contains(UserDefaults.standard.string(forKey: "tab")) }
    struct SheetView: View {
        @Query private var shows: [Exhibition]
        var body: some View {
            let tab = UserDefaults.standard.string(forKey: "tab")
            if tab == "divide" {
                if let show = shows.first { VisitSplitView(show: show) }
            } else if tab == "artist" {
                NavigationStack { ArtistDetailView(name: "오귀스트 르누아르").galleryDestinations() }
            } else {
                WorkFinderView(preview: DemoData.picture(.systemPink), near: nil, candidates: DemoData.works, currentID: "Q1118456", start: tab == "confirm" ? DemoData.works[0] : nil) { _ in } onClear: {}
            }
        }
    }
    /// 방문 화면을 작가별·지우기로 열어 보기(-tab artists, erase, remove)
    static var visitsMode: VisitsView.Mode {
        switch UserDefaults.standard.string(forKey: "tab") { case "artists": .artist; case "remove": .exhibition; default: .date }
    }
    static var selectsVisits: Bool { UserDefaults.standard.string(forKey: "tab") == "erase" }
    static var asksDelete: Bool { UserDefaults.standard.string(forKey: "tab") == "remove" }
    static var startTab: AppTab { UserDefaults.standard.string(forKey: "tab").flatMap { AppTab(rawValue: ["review", "working", "split"].contains($0) ? "discover" : $0 == "mapplace" ? "map" : ["artists", "erase", "remove"].contains($0) ? "visits" : $0) } ?? .library }

    @MainActor static func fillIfRequested(_ container: ModelContainer) {
        guard isRequested else { return }
        let context = container.mainContext
        let museums = MuseumDirectory.all
        let orsay = Place(museums.first { $0.name == "오르세 미술관" }!)
        let leeum = Place(museums.first { $0.name == "리움미술관" }!)
        leeum.isFavorite = true
        [orsay, leeum].forEach(context.insert)
        let day = Date(timeIntervalSince1970: 1_754_742_720)
        let show = Exhibition(title: "빛을 그린 사람들", startDate: day.addingTimeInterval(-86_400 * 30), endDate: day.addingTimeInterval(86_400 * 60), place: orsay)
        context.insert(show)
        let samples: [(String, String, UIColor, Place, Exhibition?)] = [
            ("시험용 작품 하나", "홍길동", .systemIndigo, orsay, show), ("시험용 작품 둘", "오귀스트 르누아르", .brown, orsay, nil), ("시험용 작품 셋", "", .systemTeal, leeum, nil),
        ]
        for (index, sample) in samples.enumerated() {
            let artwork = Artwork(takenAt: day.addingTimeInterval(Double(index) * 500), place: sample.3, exhibition: sample.4)
            context.insert(artwork)
            artwork.title = sample.0
            artwork.artist = sample.1
            artwork.medium = "캔버스에 유채"
            artwork.labelText = "명판에 적힌 글 예시"
            artwork.parts = ["노란 동그라미: 화면을 비추는 해를 나타냅니다.", "푸른 바탕: 해가 지고 난 뒤의 고요함을 뜻하는 것으로 보기도 합니다."]
            artwork.autoParts = artwork.parts
            artwork.isFavorite = index == 0
            for (order, kind) in [PhotoKind.art, .label].enumerated() {
                let image = UIGraphicsImageRenderer(size: CGSize(width: 800, height: 600)).image { area in
                    (kind == .art ? sample.2 : .white).setFill()
                    area.fill(CGRect(x: 0, y: 0, width: 800, height: 600))
                    UIColor.systemYellow.setFill()
                    if kind == .art { area.cgContext.fillEllipse(in: CGRect(x: 250, y: 150, width: 300, height: 300)) }
                }
                let photo = ArtPhoto(draft: DraftPhoto(takenAt: artwork.takenAt, width: 800, height: 600, kind: kind, preview: image.jpegData(compressionQuality: 0.7)!), order: order)
                context.insert(photo)
                photo.artwork = artwork
            }
        }
        try? context.save()
    }
    #else
    static let isRequested = false
    static let opensDetail = false
    static let opensMapPlace = false
    static let reviewDrafts: [DraftPhoto]? = nil
    static let reviewGroups: [DraftGroup]? = nil
    static let opensSheet = false
    static let visitsMode = VisitsView.Mode.date
    static let selectsVisits = false
    static let asksDelete = false
    struct SheetView: View { var body: some View { EmptyView() } }
    static let startTab = AppTab.library
    static func fillIfRequested(_ container: ModelContainer) {}
    #endif
}

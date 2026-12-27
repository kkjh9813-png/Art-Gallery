// 개발 중 화면을 확인하기 위한 가짜 자료. 배포용(Release) 앱에는 들어가지 않습니다.
import GalleryCore
import SwiftData
import SwiftUI

enum DemoData {
    #if DEBUG
    static var isRequested: Bool { CommandLine.arguments.contains("-demo") }
    static var opensDetail: Bool { UserDefaults.standard.string(forKey: "tab") == "detail" }
    static var startTab: AppTab { UserDefaults.standard.string(forKey: "tab").flatMap(AppTab.init(rawValue:)) ?? .library }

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
            ("시험용 작품 하나", "홍길동", .systemIndigo, orsay, show), ("시험용 작품 둘", "홍길동", .brown, orsay, nil), ("시험용 작품 셋", "", .systemTeal, leeum, nil),
        ]
        for (index, sample) in samples.enumerated() {
            let artwork = Artwork(takenAt: day.addingTimeInterval(Double(index) * 500), place: sample.3, exhibition: sample.4)
            context.insert(artwork)
            artwork.title = sample.0
            artwork.artist = sample.1
            artwork.medium = "캔버스에 유채"
            artwork.labelText = "명판에 적힌 글 예시"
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
    static let startTab = AppTab.library
    static func fillIfRequested(_ container: ModelContainer) {}
    #endif
}

// Apple 기능(SwiftData, Vision)과 함께 도는 부분을 시뮬레이터에서 확인합니다.
import GalleryCore
import SwiftData
import UIKit
import XCTest
@testable import ArtGallery

@MainActor
final class AppTests: XCTestCase {
    private var container: ModelContainer!
    private var context: ModelContext { container.mainContext }
    override func setUp() async throws { container = try Storage.makeContainer(inMemory: true) }

    private func labelImage() -> Data {
        UIGraphicsImageRenderer(size: CGSize(width: 1200, height: 900)).jpegData(withCompressionQuality: 0.9) { area in
            UIColor.white.setFill()
            area.fill(CGRect(x: 0, y: 0, width: 1200, height: 900))
            let text = "Claude Monet (1840-1926)\nWater Lilies\n1916\nOil on canvas" as NSString
            text.draw(in: CGRect(x: 80, y: 100, width: 1100, height: 700), withAttributes: [.font: UIFont.systemFont(ofSize: 80), .foregroundColor: UIColor.black])
        }
    }
    private func plainImage() -> Data {
        UIGraphicsImageRenderer(size: CGSize(width: 800, height: 600)).jpegData(withCompressionQuality: 0.9) { area in
            UIColor.brown.setFill()
            area.fill(CGRect(x: 0, y: 0, width: 800, height: 600))
        }
    }
    private func draft(_ data: Data, _ kind: PhotoKind, id: String, included: Bool = true) -> DraftPhoto {
        DraftPhoto(assetID: id, takenAt: Date(timeIntervalSince1970: 1_754_742_720), width: 800, height: 600, kind: kind, isIncluded: included, preview: data)
    }

    func testSaveReadsLabelAndBundles() async throws {
        var location = LocationChoice(museum: MuseumDirectory.all[0])
        location.show = .new
        location.title = "기획전"
        let target = location.resolve(in: context)
        let saved = try await PhotoImport.save([draft(plainImage(), .art, id: "a"), draft(labelImage(), .label, id: "b"), draft(plainImage(), .art, id: "c", included: false)],
                                               place: target.place, exhibition: target.exhibition, in: context)
        XCTAssertEqual(saved.count, 1)
        XCTAssertEqual(saved[0].photos?.count, 2)
        XCTAssertEqual([saved[0].title, saved[0].artist, saved[0].year, saved[0].medium], ["Water Lilies", "Claude Monet", "1916", "Oil on canvas"])
        XCTAssertEqual(saved[0].cover?.localID, "a")
        XCTAssertEqual(LocationChoice(museum: MuseumDirectory.all[0]).resolve(in: context).place?.uuid, target.place?.uuid, "같은 장소를 두 번 만들지 않는다")
    }

    func testVisionTellsLabelFromPicture() throws {
        let label = try VisionAnalyzer.signals(of: XCTUnwrap(UIImage(data: labelImage())?.cgImage))
        let plain = try VisionAnalyzer.signals(of: XCTUnwrap(UIImage(data: plainImage())?.cgImage))
        XCTAssertEqual(PhotoClassifier.kind(for: label), .label, "\(label)")
        XCTAssertEqual(PhotoClassifier.kind(for: plain), .art, "\(plain)")
    }

    func testDeletingPlaceKeepsArtworks() async throws {
        let target = LocationChoice(museum: MuseumDirectory.all[0]).resolve(in: context)
        try await PhotoImport.save([draft(plainImage(), .art, id: "a")], place: target.place, exhibition: nil, in: context)
        context.delete(try XCTUnwrap(target.place))
        try context.save()
        let left = try context.fetch(FetchDescriptor<Artwork>())
        XCTAssertEqual(left.count, 1)
        XCTAssertNil(left[0].place)
    }

    func testSuggestionsSkipSavedAndDismissed() async throws {
        let point = try XCTUnwrap(MuseumDirectory.all[0].coordinate)
        for index in 0..<3 {
            let record = ScanRecord(assetID: "\(index)")
            record.takenAt = Date(timeIntervalSince1970: 1_754_742_720 + Double(index) * 60)
            record.latitude = point.latitude
            record.longitude = point.longitude
            record.width = 800
            record.height = 600
            record.looksLikeArt = true
            context.insert(record)
        }
        try context.save()
        let worker = ScanWorker(modelContainer: container)
        var found = try await worker.suggestions()
        XCTAssertEqual(found.first?.photos.count, 3)

        // 0번은 저장했고(기기를 바꿔 주소가 달라진 상황), 1번은 넘겼습니다.
        try await PhotoImport.save([draft(plainImage(), .art, id: "다른 주소")], place: nil, exhibition: nil, in: context)
        try await worker.setDismissed(["1"], true)
        found = try await ScanWorker(modelContainer: container).suggestions()
        XCTAssertEqual(found.flatMap(\.photos).map(\.id), ["2"])
    }

    func testModelsAreReadyForCloudKit() {
        for entity in Schema([Place.self, Exhibition.self, Artwork.self, ArtPhoto.self]).entities {
            XCTAssertTrue(entity.uniquenessConstraints.isEmpty, entity.name)
            for attribute in entity.attributes { XCTAssertTrue(attribute.isOptional || attribute.defaultValue != nil, "\(entity.name).\(attribute.name)") }
            for relation in entity.relationships { XCTAssertTrue(relation.isOptional, "\(entity.name).\(relation.name)") }
        }
    }
}

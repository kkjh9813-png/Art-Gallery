// Apple 기능(SwiftData, Vision)과 함께 도는 부분을 시뮬레이터에서 확인합니다.
import CoreLocation
import GalleryCore
import Photos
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
    /// 세로로 찍은, 전시물이 아닌 사진
    private func familyImage() -> Data {
        UIGraphicsImageRenderer(size: CGSize(width: 600, height: 800)).jpegData(withCompressionQuality: 0.9) { area in
            UIColor.green.setFill()
            area.fill(CGRect(x: 0, y: 0, width: 600, height: 800))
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

    func testMixedPhotosAreGroupedAndEditable() async throws {
        func photo(_ minutes: Double, _ museum: Int?) -> DraftPhoto {
            var item = draft(plainImage(), .art, id: "\(minutes)")
            item.takenAt = item.takenAt?.addingTimeInterval(minutes * 60)
            item.coordinate = museum.flatMap { MuseumDirectory.all[$0].coordinate }
            return item
        }
        let far = try XCTUnwrap(MuseumDirectory.all.firstIndex { $0.name == "오르세 미술관" })
        var groups = DraftGroups.make([photo(0, 0), photo(5, nil), photo(9, 0), photo(4000, far)], in: context)
        XCTAssertEqual(groups.map { $0.location.museum?.name }, [MuseumDirectory.all[0].name, "오르세 미술관"])
        XCTAssertEqual(groups.map(\.drafts.count), [3, 1])

        DraftGroups.split(&groups, at: groups[0].drafts[1].id)
        XCTAssertEqual(groups.map(\.drafts.count), [1, 2, 1])
        XCTAssertEqual(groups[1].location.museum, groups[0].location.museum, "나눠도 장소는 그대로")
        DraftGroups.move(&groups, photo: groups[0].drafts[0].id, to: groups[2].id)
        XCTAssertEqual(groups.map(\.drafts.count), [2, 2])
        DraftGroups.mergeWithPrevious(&groups, groups[1].id)
        XCTAssertEqual(groups.map(\.drafts.count), [4])

        // 두 묶음에 같은 새 전시회를 적으면 하나만 만들어진다
        var choice = LocationChoice(museum: MuseumDirectory.all[0])
        choice.show = .new
        choice.title = "기획전"
        XCTAssertEqual(choice.resolve(in: context).exhibition?.uuid, choice.resolve(in: context).exhibition?.uuid)
    }

    func testRewritingKeepsMyWords() async {
        let artwork = Artwork(takenAt: nil, place: nil, exhibition: nil)
        context.insert(artwork)
        artwork.about = "내가 쓴 설명"
        artwork.apply(WrittenGuide(about: "자동 1", features: ["특징 1"], lookFor: ["보기 1"]))
        artwork.lookFor.append("내가 덧붙인 줄")
        artwork.apply(WrittenGuide(about: "자동 2", features: ["특징 2"], lookFor: ["보기 2"]))
        XCTAssertEqual(artwork.about, "내가 쓴 설명", "두 번 눌러도 직접 쓴 글은 그대로")
        XCTAssertEqual(artwork.features, ["특징 2"])
        XCTAssertEqual(artwork.lookFor, ["보기 1", "내가 덧붙인 줄"])

        artwork.parts = ["다리: 내가 쓴 뜻"]
        await PartsFinder.fill(artwork, article: nil)
        XCTAssertEqual(artwork.parts, ["다리: 내가 쓴 뜻"])
    }

    /// 보호 수준은 실제 아이폰에서만 효과가 있고, 여기서는 저장소가 그대로 열리는지만 확인합니다.
    func testProtectionKeepsFilesReadable() throws {
        let folder = URL.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: folder.appending(path: "in"), withIntermediateDirectories: true)
        let file = folder.appending(path: "in/a")
        try Data("기록".utf8).write(to: file)
        DataProtection.apply(to: folder)
        XCTAssertEqual(try Data(contentsOf: file), Data("기록".utf8))
    }

    func testRetryAfterFailureDoesNotSaveTwice() async throws {
        struct Full: Error {}
        var groups = ["a", "b", "c"].map { DraftGroup(drafts: [draft(plainImage(), .art, id: $0)]) }
        var isFull = true
        func saveGroup(_ group: DraftGroup) async throws -> [Artwork] {
            if isFull, group.drafts[0].assetID == "b" { throw Full() }
            return try await PhotoImport.save(group.drafts, place: nil, exhibition: nil, in: context)
        }
        let first = await DraftSaving.save(&groups, progress: { _, _ in }, saveGroup: saveGroup)
        XCTAssertFalse(first.isComplete)
        XCTAssertEqual(groups.map { $0.drafts[0].assetID }, ["b", "c"])
        isFull = false
        let second = await DraftSaving.save(&groups, progress: { _, _ in }, saveGroup: saveGroup)
        XCTAssertTrue(second.isComplete)
        XCTAssertEqual(try context.fetch(FetchDescriptor<ArtPhoto>()).compactMap(\.localID).sorted(), ["a", "b", "c"])
    }

    /// 설명을 쓰는 중에 "알아보기"를 눌러도 작품 찾기를 건너뛰지 않는다
    func testIdentifyIsRememberedPerArtwork() async throws {
        UserDefaults.standard.set(false, forKey: SettingKey.lookUp) // 인터넷 없이
        defer { UserDefaults.standard.removeObject(forKey: SettingKey.lookUp) }
        let saved = try await PhotoImport.save([draft(plainImage(), .art, id: "a"), draft(plainImage(), .art, id: "b")], place: nil, exhibition: nil, in: context)
        let writer = ArtworkWriter()
        writer.enqueue([saved[0]])
        writer.enqueue([saved[1]], identify: true)
        for _ in 0..<600 where writer.isWorking { try await Task.sleep(for: .milliseconds(100)) }
        XCTAssertFalse(writer.isWorking)
        XCTAssertNil(writer.guesses[saved[0].uuid])
        XCTAssertNotNil(writer.guesses[saved[1].uuid])
    }

    func testChosenWorkFillsDetails() async throws {
        var item = draft(plainImage(), .art, id: "a")
        item.chosen = CatalogWork(id: "Q1", title: "수련", artist: "클로드 모네", year: "1906년", medium: "캔버스에 유채")
        let saved = try await PhotoImport.save([item], place: nil, exhibition: nil, in: context)
        XCTAssertEqual([saved[0].title, saved[0].artist, saved[0].year, saved[0].catalogID], ["수련", "클로드 모네", "1906년", "Q1"])
        XCTAssertFalse(saved[0].about.isEmpty)
    }

    /// 가상 아이폰의 Vision은 어떤 그림이든 같은 특징을 돌려줘서 비교할 수 없습니다. 그래서 8×8로 줄인 색을 특징으로 씁니다.
    /// 실제 Vision의 정확도는 맥에서 tools/artindex/evaluate.swift로 잽니다.
    private nonisolated static func colors(of image: CGImage) -> [Float]? {
        let count = 8 * 8 * 4
        guard let area = CGContext(data: nil, width: 8, height: 8, bitsPerComponent: 8, bytesPerRow: 32, space: CGColorSpaceCreateDeviceRGB(),
                                   bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return nil }
        area.interpolationQuality = .high
        area.draw(image, in: CGRect(x: 0, y: 0, width: 8, height: 8))
        guard let drawn = area.data?.bindMemory(to: UInt8.self, capacity: count) else { return nil }
        let values = (0..<count).filter { $0 % 4 != 3 }.map { Float(drawn[$0]) - 128 }
        let size = values.reduce(0) { $0 + $1 * $1 }.squareRoot()
        return size > 0 ? values.map { $0 / size } : nil
    }

    /// 인터넷 대신 정해 둔 답을 돌려주며 목록 → 그림 → 비교 → 세부 정보 순서를 확인합니다.
    func testCatalogFindsPhotographedPainting() async throws {
        func painting(_ seed: Int) -> UIImage {
            UIGraphicsImageRenderer(size: CGSize(width: 400, height: 300)).image { area in
                UIColor(red: 0.93, green: 0.88, blue: 0.75, alpha: 1).setFill() // 칠하지 않으면 투명해서 놓인 곳마다 다른 그림이 됩니다.
                area.fill(CGRect(x: 0, y: 0, width: 400, height: 300))
                for i in 0..<60 {
                    UIColor(hue: CGFloat((i * 37 + seed * 91) % 100) / 100, saturation: 0.8, brightness: 0.9, alpha: 1).setFill()
                    let box = CGRect(x: (i * 83 * seed) % 380, y: (i * 47 + seed * 60) % 280, width: 20 + (i * seed * 7) % 90, height: 15 + (i * 13) % 60)
                    if seed == 1 { area.cgContext.fillEllipse(in: box) } else { area.fill(box) }
                }
            }
        }
        let folder = URL.temporaryDirectory.appending(path: UUID().uuidString)
        let images = ["A.jpg": painting(1).jpegData(compressionQuality: 0.8)!, "B.jpg": painting(2).jpegData(compressionQuality: 0.8)!]
        let fetch: ArtworkCatalog.Fetch = { url in
            if url.host() == "thumb.wikimedia.org" { return images[url.pathComponents[url.pathComponents.count - 2]]! }
            if url.query()!.contains("wikibase%3Aaround") || url.query()!.contains("wikibase:around") {
                return Data(#"{"results":{"bindings":[{"i":{"value":"http://w/entity/Q1"},"img":{"value":"http://c/A.jpg"}},{"i":{"value":"http://w/entity/Q2"},"img":{"value":"http://c/B.jpg"}}]}}"#.utf8)
            }
            return Data(#"{"results":{"bindings":[{"i":{"value":"http://w/entity/Q2"},"ko":{"value":"네모"}},{"i":{"value":"http://w/entity/Q1"},"ko":{"value":"동그라미"}}]}}"#.utf8)
        }
        let catalog = ArtworkCatalog(folder: folder, famous: [], fetch: fetch, describe: { Self.colors(of: $0) })
        // 직접 등록한 장소라면 위치를 보내지 않는다
        await catalog.prepare(near: Coordinate(latitude: 1, longitude: 1))
        let nothing = await catalog.identify(images["A.jpg"]!)
        XCTAssertTrue(nothing.candidates.isEmpty)
        await catalog.prepare(near: MuseumDirectory.all[0].coordinate)
        // 회색 벽에 걸린 모습
        let photo = UIGraphicsImageRenderer(size: CGSize(width: 900, height: 700)).image { area in
            UIColor.lightGray.setFill(); area.fill(CGRect(x: 0, y: 0, width: 900, height: 700))
            painting(1).draw(in: CGRect(x: 200, y: 150, width: 500, height: 375))
        }.jpegData(compressionQuality: 0.8)!
        let found = await catalog.identify(photo)
        XCTAssertEqual(found.candidates.first?.title, "동그라미")
        XCTAssertEqual(found.candidates.first?.isPart, false)

        // 그림의 가운데만 가까이서 찍은 사진
        let whole = try XCTUnwrap(UIImage(data: images["A.jpg"]!)?.cgImage)
        let middle = try XCTUnwrap(whole.cropping(to: CGRect(x: whole.width / 4, y: whole.height / 4, width: whole.width / 2, height: whole.height / 2)))
        let closeUp = await catalog.identify(try XCTUnwrap(UIImage(cgImage: middle).jpegData(compressionQuality: 0.8)))
        XCTAssertEqual(closeUp.candidates.first?.title, "동그라미")
        XCTAssertEqual(closeUp.candidates.first?.isPart, true)
        // 가운데를 좁혀 보고 더한 후보는 보여 주기만 하고 자동으로 정하지 않는다
        let extra = await catalog.found(from: [.init(id: "Q1", distance: 0.1, isPart: false, isExtra: true)])
        XCTAssertNil(extra.best)
        XCTAssertEqual(extra.candidates.map(\.id), ["Q1"])
        let picture = await catalog.wholePicture(of: "Q1", near: MuseumDirectory.all[0].coordinate)
        XCTAssertEqual(picture, images["A.jpg"])

        // 다시 켜면 인터넷 없이도 비교할 수 있다
        let reopened = ArtworkCatalog(folder: folder, famous: [], fetch: { url in
            guard url.host() == "query.wikidata.org" else { throw URLError(.notConnectedToInternet) }
            return try await fetch(url)
        }, describe: { Self.colors(of: $0) })
        let again = await reopened.identify(photo)
        XCTAssertEqual(again.candidates.first?.id, "Q1")
        let size = await reopened.size()
        XCTAssertGreaterThan(size, 0)

        await reopened.clear()
        XCTAssertFalse(FileManager.default.fileExists(atPath: folder.path), "모두 지우면 다녀온 곳의 흔적이 남지 않는다")
    }

    func testVisionTellsLabelFromPicture() throws {
        let label = try VisionAnalyzer.signals(of: XCTUnwrap(UIImage(data: labelImage())?.cgImage))
        let plain = try VisionAnalyzer.signals(of: XCTUnwrap(UIImage(data: plainImage())?.cgImage))
        XCTAssertEqual(PhotoClassifier.kind(for: label), .label, "\(label)")
        XCTAssertEqual(PhotoClassifier.kind(for: plain), .art, "\(plain)")
    }

    func testExhibitionIsFoundByDateAndPlace() async throws {
        let busan = try XCTUnwrap(MuseumDirectory.all.first { $0.name == "부산현대미술관" })
        let day = try XCTUnwrap(ISO8601DateFormatter().date(from: "2025-06-15T03:00:00Z"))
        let asked = Asked()
        let finder = ExhibitionFinder(key: "k") { url in
            await asked.add(url)
            let item = "<item><title>기획전</title><startDate>20250601</startDate><endDate>20250630</endDate><place>부산현대미술관</place><realmName>전시</realmName><gpsX>128.9427</gpsX><gpsY>35.1092</gpsY></item>"
            // 하루로 물으면 비어 있고, 넓게 물으면 나오는 경우
            return Data("<response><resultCode>00</resultCode><totalCount>1</totalCount><items>\(url.query?.contains("from=20250615") == true ? "" : item)</items></response>".utf8)
        }
        let result = try await finder.find(at: busan, on: day)
        XCTAssertEqual(result.best?.title, "기획전")
        var choice = LocationChoice(museum: busan)
        choice.apply(result)
        let first = choice.resolve(in: context).exhibition
        XCTAssertEqual(first?.period, "2025.06.01 – 2025.06.30")
        XCTAssertEqual(first?.uuid, choice.resolve(in: context).exhibition?.uuid, "같은 전시회를 두 번 만들지 않는다")

        let urls = await asked.urls
        XCTAssertEqual(urls.count, 2)
        XCTAssertTrue(urls.allSatisfy { $0.host() == "apis.data.go.kr" && $0.scheme == "https" })
        XCTAssertFalse(ExhibitionFinder(key: nil).canSearch(busan), "인증키가 없으면 한국 전시회는 묻지 않는다")
        let home = Museum(name: "우리 집", country: "대한민국", coordinate: .init(latitude: 37.1, longitude: 127.9))
        XCTAssertFalse(finder.canSearch(home), "직접 등록한 장소는 밖으로 보내지 않는다")
    }

    func testPosterPhotoFillsExhibition() async throws {
        let leeum = try XCTUnwrap(MuseumDirectory.all.first { $0.name == "리움미술관" })
        let day = try XCTUnwrap(ISO8601DateFormatter().date(from: "2025-06-15T03:00:00Z"))
        let poster = UIGraphicsImageRenderer(size: CGSize(width: 900, height: 1200)).jpegData(withCompressionQuality: 0.9) { area in
            UIColor.white.setFill()
            area.fill(CGRect(x: 0, y: 0, width: 900, height: 1200))
            for (text, size, y) in [("빛을 그린 사람들", 96.0, 200.0), ("2025.6.1 - 2025.9.30", 48, 520), ("리움미술관", 44, 640)] {
                (text as NSString).draw(at: CGPoint(x: 60, y: y), withAttributes: [.font: UIFont.boldSystemFont(ofSize: size), .foregroundColor: UIColor.black])
            }
        }
        let photos = [draft(poster, .label, id: "p"), draft(plainImage(), .art, id: "a"), draft(labelImage(), .label, id: "l")]
        let readings = await PosterReader.read(photos, on: day, at: leeum)
        XCTAssertEqual(Array(readings.keys), [photos[0].id], "작품 명판은 전시회로 읽지 않는다")
        let found = readings[photos[0].id] ?? []
        XCTAssertEqual(found.first?.title.filter { !$0.isWhitespace }, "빛을그린사람들", "\(found)")
        XCTAssertEqual(found.first?.period, "2025.06.01 – 2025.09.30")

        var choice = LocationChoice(museum: leeum)
        choice.use(try XCTUnwrap(found.first))
        XCTAssertTrue(choice.isValid)

        // 읽은 전시회가 묶음에 채워지고 포스터는 저장에서 빠진다
        let groups = DraftGroups.arrange(DraftGroup(location: LocationChoice(museum: leeum), drafts: photos), by: readings)
        XCTAssertEqual(groups.map(\.location.show), [.new])
        XCTAssertEqual(groups[0].drafts.map(\.isIncluded), [false, true, true])
        let other = PosterReading(title: "밤", start: day.addingTimeInterval(-86_400), end: day)
        let two = photos + [draft(plainImage(), .art, id: "p2"), draft(plainImage(), .art, id: "b")]
        let split = DraftGroups.arrange(DraftGroup(location: LocationChoice(museum: leeum), drafts: two), by: readings.merging([two[3].id: [other]]) { a, _ in a })
        XCTAssertEqual(split.map { $0.drafts.compactMap(\.assetID) }, [["p", "a", "l"], ["p2", "b"]], "전시회 두 곳은 찍은 순서로 나눈다")
        XCTAssertEqual(split.last?.location.title, "밤")

        // 이미 저장한 작품 가운데 같은 날 같은 곳의 것만 함께 묶는다
        let place = Place(leeum)
        context.insert(place)
        let works = [0, 3_600, 90_000].map { Artwork(takenAt: day.addingTimeInterval($0), place: place, exhibition: nil) }
        works.forEach(context.insert)
        XCTAssertEqual(works[0].sameVisitWithoutExhibition.map(\.uuid), [works[1].uuid])
        XCTAssertEqual(choice.resolve(in: context).exhibition?.period, "2025.06.01 – 2025.09.30", "시간대가 달라도 날짜가 밀리지 않는다")

        let many = (0..<30).map { draft(plainImage(), $0 == 10 ? .label : .art, id: "\($0)") }
        XCTAssertEqual(PosterReader.worthReading(many).compactMap(\.assetID), ["0", "1", "28", "29", "10"])
    }

    private actor Asked {
        var urls: [URL] = []
        func add(_ url: URL) { urls.append(url) }
    }

    func testExhibitModelIsBundled() throws {
        let model = try XCTUnwrap(ExhibitModel.shared)
        XCTAssertEqual(model.weights.count, 768)
        XCTAssertLessThan(model.museumLimit, model.limit, "미술관에서는 조금 너그럽게")
        XCTAssertFalse(model.isExhibit([1, 2], isInMuseum: true), "길이가 다르면 고르지 않는다")
        let vector = model.weights.map { $0 > 0 ? Float(0.05) : -0.05 }
        XCTAssertTrue(model.isExhibit(vector, isInMuseum: false))
        XCTAssertFalse(model.isExhibit(vector.map { -$0 }, isInMuseum: true))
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

    /// 넘긴 방문은 새 사진이 더 발견되거나 앱을 다시 켜도 나오지 않는다
    func testSkippedVisitDoesNotComeBack() async throws {
        let point = try XCTUnwrap(MuseumDirectory.all[0].coordinate)
        func add(_ id: String, _ minutes: Double) throws {
            let record = ScanRecord(assetID: id)
            record.takenAt = Date(timeIntervalSince1970: 1_754_742_720 + minutes * 60)
            record.latitude = point.latitude
            record.longitude = point.longitude
            record.looksLikeArt = true
            context.insert(record)
            try context.save()
        }
        try add("a", 0)
        try add("b", 5)
        let scanner = LibraryScanner(container: container)
        await scanner.refreshSuggestions()
        await scanner.dismiss(try XCTUnwrap(scanner.suggestions.first))
        XCTAssertTrue(scanner.suggestions.isEmpty)
        try add("c", 9)
        await scanner.refreshSuggestions()
        XCTAssertTrue(scanner.suggestions.isEmpty)
        let reopened = LibraryScanner(container: container)
        await reopened.refreshSuggestions()
        XCTAssertTrue(reopened.suggestions.isEmpty)
        await reopened.restoreDismissed()
        XCTAssertEqual(reopened.suggestions.first?.photos.count, 3, "설정에서 되돌리면 다시 나온다")
    }

    func testMapPinsAreSplitByPlaceAndExhibition() throws {
        let places = [Place(MuseumDirectory.all[0]), Place(MuseumDirectory.all[1])]
        places.forEach(context.insert)
        let show = Exhibition(title: "기획전", startDate: nil, endDate: nil, place: places[0])
        context.insert(show)
        for (place, exhibition) in [(places[0], show), (places[0], nil), (places[1], nil)] { context.insert(Artwork(takenAt: nil, place: place, exhibition: exhibition)) }
        try context.save()
        XCTAssertEqual(Pin.make(places, by: .place).map(\.count).sorted(), [1, 2])
        let first = Pin.make(places, by: .exhibition)
        XCTAssertEqual(first.count, 3)
        for _ in 0..<20 { XCTAssertEqual(Pin.make(places.reversed(), by: .exhibition).map(\.id), first.map(\.id), "순서가 바뀌면 지도가 처음 위치로 돌아간다") }
    }

    /// 실제 사진 보관함으로 확인: 찾기 → 다시 찾아도 재분석 없음 → 주소가 끊긴 사진 다시 연결
    func testDeletingVisitCleansUpAndStaysAway() async throws {
        let place = Place(try XCTUnwrap(MuseumDirectory.all.first { $0.name == "오르세 미술관" }))
        let show = Exhibition(title: "르누아르 특별전", startDate: nil, endDate: nil, place: place)
        context.insert(place)
        context.insert(show)
        let day = Date(timeIntervalSince1970: 1_780_000_000)
        func add(_ id: String, _ minutes: Double, _ exhibition: Exhibition?) -> Artwork {
            let artwork = Artwork(takenAt: day.addingTimeInterval(minutes * 60), place: place, exhibition: exhibition)
            context.insert(artwork)
            let photo = ArtPhoto(draft: DraftPhoto(assetID: id, takenAt: artwork.takenAt, width: 800, height: 600, preview: plainImage()), order: 0)
            context.insert(photo)
            photo.artwork = artwork
            return artwork
        }
        let special = add("a", 0, show), permanent = add("b", 60, nil)
        try context.save()

        // 특별전 방문을 지우면 빈 전시회는 사라지고, 상설 작품이 남은 미술관은 그대로다
        let photos = try RecordDeletion.delete([special], in: context)
        XCTAssertEqual(photos.map(\.id), ["a"])
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<Exhibition>()), 0)
        XCTAssertEqual(try context.fetch(FetchDescriptor<Artwork>()).map(\.uuid), [permanent.uuid])
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<Place>()), 1)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<ArtPhoto>()), 1)

        // 미술관 이름만 지우면 작품은 남는다
        _ = try RecordDeletion.delete([], places: [place], in: context)
        XCTAssertNil(permanent.place)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<Artwork>()), 1)

        // 지운 사진은 다시 제안하지 않는다. "넘긴 제안 다시 보기"를 누르면 돌아온다
        let worker = ScanWorker(modelContainer: container)
        let point = MuseumDirectory.all.first { $0.name == "오르세 미술관" }?.coordinate
        let find: ScanWorker.Find = { ids in Dictionary(uniqueKeysWithValues: ids.map { ($0, PhotoShot(takenAt: day, coordinate: point, width: 800, height: 600)) }) }
        try await worker.skip(photos)
        let kept = try XCTUnwrap(ModelContext(container).fetch(FetchDescriptor<ScanRecord>()).first)
        XCTAssertTrue(kept.isErased)
        XCTAssertTrue(kept.takenAt == nil && kept.latitude == nil && kept.longitude == nil && kept.width == 0, "언제 어디서 찍었는지는 남기지 않는다")
        var visits = try await worker.suggestions(find: find)
        XCTAssertTrue(visits.isEmpty)

        // 지운 방문에서 사진이 나중에 더 발견돼도 다시 제안하지 않는다
        let late = ScanRecord(assetID: "늦게 발견")
        late.fill(PhotoShot(takenAt: day.addingTimeInterval(300), coordinate: point, width: 800, height: 600))
        late.looksLikeArt = true
        context.insert(late)
        context.delete(permanent)
        try context.save()
        visits = try await ScanWorker(modelContainer: container).suggestions(find: find)
        XCTAssertTrue(visits.isEmpty)

        let reopened = ScanWorker(modelContainer: container)
        try await reopened.restoreDismissed(find: find)
        visits = try await reopened.suggestions(find: find)
        XCTAssertEqual(visits.flatMap { $0.photos.map(\.id) }, ["a", "늦게 발견"])
    }

    func testRemovedPhotoStaysAwayAndEraseLeavesNothing() async throws {
        let saved = try await PhotoImport.save([draft(plainImage(), .art, id: "a"), draft(labelImage(), .label, id: "b")], place: nil, exhibition: nil, in: context)
        let label = try XCTUnwrap(saved[0].photos?.first { $0.kind == .label })
        let removed = try RecordDeletion.remove(label, in: context)
        XCTAssertEqual(removed.map(\.id), ["b"])
        XCTAssertEqual(saved[0].photos?.compactMap(\.localID), ["a"])
        try await ScanWorker(modelContainer: container).skip(removed)
        let record = try XCTUnwrap(ModelContext(container).fetch(FetchDescriptor<ScanRecord>()).first)
        XCTAssertTrue(record.isDismissed && record.kindRaw == PhotoKind.label.rawValue && record.takenAt == nil)

        // 장소 없는 전시회와 작품 없는 사진 기록까지 모두 지운다
        context.insert(Exhibition(title: "장소 없는 전시회", startDate: nil, endDate: nil, place: nil))
        context.insert(ArtPhoto(draft: draft(plainImage(), .art, id: "c"), order: 0))
        let place = Place(MuseumDirectory.all[0])
        context.insert(place)
        context.insert(Exhibition(title: "기획전", startDate: nil, endDate: nil, place: place))
        try context.save()
        try RecordDeletion.eraseAll(in: context)
        let rest = ModelContext(container)
        XCTAssertEqual(try rest.fetchCount(FetchDescriptor<Artwork>()), 0)
        XCTAssertEqual(try rest.fetchCount(FetchDescriptor<ArtPhoto>()), 0)
        XCTAssertEqual(try rest.fetchCount(FetchDescriptor<Exhibition>()), 0)
        XCTAssertEqual(try rest.fetchCount(FetchDescriptor<Place>()), 0)
        XCTAssertEqual(try rest.fetchCount(FetchDescriptor<ScanRecord>()), 0)
    }

    func testFavoritePlaceIsKept() throws {
        let place = Place(MuseumDirectory.all[0])
        place.isFavorite = true
        context.insert(place)
        let artwork = Artwork(takenAt: nil, place: place, exhibition: nil)
        context.insert(artwork)
        _ = try RecordDeletion.delete([artwork], in: context)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<Place>()), 1)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<Artwork>()), 0)
    }

    func testArtworksAreGroupedByArtist() async throws {
        let place = Place(try XCTUnwrap(MuseumDirectory.all.first { $0.name == "오르세 미술관" }))
        context.insert(place)
        let works = ["Auguste Renoir", "오귀스트 르누아르", "클로드 모네", ""].map { name in
            let artwork = Artwork(takenAt: nil, place: place, exhibition: nil)
            context.insert(artwork)
            artwork.artist = name
            return artwork
        }
        let answer = Data(#"{"results":{"bindings":[{"a":{"value":"http://w/entity/Q39931"},"ko":{"value":"오귀스트 르누아르"},"en":{"value":"Pierre-Auguste Renoir"}}]}}"#.utf8)
        let names = Data(#"{"results":{"bindings":[{"i":{"value":"http://w/entity/Q39931"},"labels":{"value":"ko:오귀스트 르누아르\nfr:Auguste Renoir\nen:Pierre-Auguste Renoir"},"spoken":{"value":"fr"}}]}}"#.utf8)
        let catalog = ArtworkCatalog(folder: URL.temporaryDirectory.appending(path: UUID().uuidString), famous: [], fetch: { $0.query()!.contains("P1559") ? names : answer })
        let directory = ArtistDirectory()
        await directory.load(for: works, catalog: catalog)
        let groups = directory.groups(works)
        XCTAssertEqual(groups.map(\.name), ["Auguste Renoir (오귀스트 르누아르)", "클로드 모네", "작가를 모르는 작품"])
        XCTAssertEqual(groups.map(\.artworks.count), [2, 1, 1])
        XCTAssertEqual(directory.fullName("Renoir"), "Auguste Renoir (오귀스트 르누아르)")
    }

    /// 오르세 상설과 르누아르 특별전을 같은 날 본 경우
    func testSameDayVisitIsSplitByPaintings() async throws {
        let orsay = try XCTUnwrap(MuseumDirectory.all.first { $0.name == "오르세 미술관" })
        let day = Date(timeIntervalSince1970: 1_780_000_000)
        func photo(_ minutes: Double, _ id: String, _ kind: PhotoKind = .art, _ work: CatalogWork? = nil) -> DraftPhoto {
            var item = DraftPhoto(assetID: id, takenAt: day.addingTimeInterval(minutes * 60), width: 800, height: 600, kind: kind, preview: plainImage())
            item.chosen = work
            return item
        }
        var renoir = CatalogWork(id: "Q10", title: "그네", originalTitle: "La Balançoire", artist: "오귀스트 르누아르", year: "1876년")
        renoir.artistOriginal = "Pierre-Auguste Renoir"
        let gogh = CatalogWork(id: "Q11", title: "자화상", artist: "빈센트 반 고흐", year: "1889년")
        var location = LocationChoice(museum: orsay)
        location.found = [FoundExhibition(title: "Renoir et l'amour", start: day.addingTimeInterval(-86_400 * 9), end: day.addingTimeInterval(86_400 * 9), place: orsay.name)]
        location.show = .found(location.found[0]) // 그날 열린 전시회가 하나뿐이라 모두 특별전으로 묶이던 상황
        let label = photo(41, "l", .label)
        let group = DraftGroup(location: location, drafts: [photo(0, "a", .art, renoir), photo(2, "b"), photo(40, "c", .art, gogh), label, photo(43, "d")])
        let options = ShowOption.all(in: location, registered: [], on: day)
        let clues = ShowClues(museum: orsay, owned: ["Q10", "Q11"])
        var made = DraftGroups.divide(group, options: options, clues: clues, texts: [label.id: "Vincent van Gogh\n1889"])
        XCTAssertEqual(made.map { $0.drafts.compactMap(\.assetID) }, [["a", "b"], ["c", "l", "d"]])
        XCTAssertEqual(made.map(\.kindName), ["Renoir et l'amour", "상설"])
        XCTAssertEqual(made.flatMap { $0.drafts.map(\.needsCheck) }, [false, true, false, false, true])

        // 특별전에 갔다는 단서가 없으면 그날 열렸다는 이유만으로 특별전이 되지 않는다
        let plain = DraftGroups.divide(DraftGroup(location: location, drafts: [photo(0, "c", .art, gogh)]), options: options, clues: clues)
        XCTAssertEqual(plain.map(\.kindName), ["상설"])

        // 여러 장을 한꺼번에 옮긴다
        DraftGroups.move(&made, photos: Set(made[1].drafts.suffix(2).map(\.id)), to: made[0].id)
        XCTAssertEqual(made.map { $0.drafts.compactMap(\.assetID) }, [["a", "b", "l", "d"], ["c"]])
        XCTAssertFalse(made[0].drafts.last!.needsCheck)

        // 상설 ↔ 특별전 단추
        made[1].location.makeSpecial(registered: [], on: day)
        XCTAssertEqual(made[1].kindName, "Renoir et l'amour")
    }

    func testSavedVisitCanBeSplitAgain() async throws {
        let place = Place(try XCTUnwrap(MuseumDirectory.all.first { $0.name == "오르세 미술관" }))
        let show = Exhibition(title: "르누아르 특별전", startDate: nil, endDate: nil, place: place)
        context.insert(place)
        context.insert(show)
        let day = Date(timeIntervalSince1970: 1_780_000_000)
        for (index, artist) in ["오귀스트 르누아르", "빈센트 반 고흐", "에드가 드가"].enumerated() {
            let artwork = Artwork(takenAt: day.addingTimeInterval(Double(index) * 600), place: place, exhibition: index == 2 ? nil : show)
            context.insert(artwork)
            artwork.artist = artist
        }
        let offline = ArtworkCatalog(folder: URL.temporaryDirectory.appending(path: UUID().uuidString), famous: [], fetch: { _ in throw URLError(.notConnectedToInternet) })
        var rows = await SavedSplit.propose(for: show, catalog: offline) { _, _ in }
        XCTAssertEqual(rows.map(\.isSpecial), [true, false, false])
        SavedSplit.apply(rows, to: show)
        XCTAssertEqual(show.artworks?.map(\.artist), ["오귀스트 르누아르"])
        rows[1].choose(true)
        SavedSplit.apply(rows, to: show)
        XCTAssertEqual(show.artworks?.count, 2)
    }

    func testConfirmedWorkReplacesAutomaticText() async throws {
        let artwork = Artwork(takenAt: nil, place: nil, exhibition: nil)
        context.insert(artwork)
        artwork.fillEmpty(from: CatalogWork(id: "Q1", title: "수련", originalTitle: "Nymphéas", artist: "클로드 모네", year: "1906년", medium: "캔버스에 유채"))
        XCTAssertEqual(artwork.title, "Nymphéas (수련)")
        artwork.note = "좋았다"
        let swing = CatalogWork(id: "Q2", title: "그네", originalTitle: "La Balançoire", artist: "오귀스트 르누아르", year: "1876년")
        artwork.replace(with: swing)
        XCTAssertEqual([artwork.title, artwork.artist, artwork.year, artwork.medium, artwork.catalogID, artwork.note], ["La Balançoire (그네)", "오귀스트 르누아르", "1876년", "", "Q2", "좋았다"])
        XCTAssertTrue(artwork.about.contains("르누아르"))
        artwork.about = "내가 쓴 설명"
        artwork.labelText = "Claude Monet (1840-1926)\nWater Lilies\n1916\nOil on canvas"
        artwork.forgetWork()
        XCTAssertEqual(artwork.about, "내가 쓴 설명")
        XCTAssertEqual(artwork.catalogID, "")
        XCTAssertTrue(artwork.artist.contains("Monet"), "명판에서 읽은 것은 남는다")
    }

    func testOldTitlesAreReordered() async throws {
        let answer = Data(#"{"results":{"bindings":[{"i":{"value":"http://w/entity/Q1"},"ko":{"value":"발코니"},"en":{"value":"The Balcony"},"labels":{"value":"en:The Balcony\nfr:Le Balcon"},"spoken":{"value":"fr"}}]}}"#.utf8)
        let catalog = ArtworkCatalog(folder: URL.temporaryDirectory.appending(path: UUID().uuidString), famous: [], fetch: { _ in answer })
        let defaults = try XCTUnwrap(UserDefaults(suiteName: UUID().uuidString))
        let works = ["발코니 (The Balcony)", "내가 고친 제목"].map { title in
            let artwork = Artwork(takenAt: nil, place: nil, exhibition: nil)
            context.insert(artwork)
            artwork.title = title
            artwork.catalogID = "Q1"
            return artwork
        }
        await TitleUpdater.run(in: context, catalog: catalog, defaults: defaults)
        XCTAssertEqual(works.map(\.title), ["Le Balcon (발코니)", "내가 고친 제목"])
    }

    func testRealLibraryScanAndRelink() async throws {
        guard PHPhotoLibrary.authorizationStatus(for: .readWrite) == .authorized else { throw XCTSkip("사진 접근 권한이 없는 시뮬레이터") }
        let museum = MuseumDirectory.all[0]
        let point = try XCTUnwrap(museum.coordinate)
        let start = Date().addingTimeInterval(-86_400)
        let images = [plainImage(), labelImage(), labelImage(), familyImage()]
        try await PHPhotoLibrary.shared().performChanges {
            for (index, data) in images.enumerated() {
                let request = PHAssetCreationRequest.forAsset()
                request.addResource(with: .photo, data: data, options: nil)
                request.creationDate = start.addingTimeInterval(Double(index) * 60)
                if index != 2 { request.location = CLLocation(latitude: point.latitude, longitude: point.longitude) } // 세 번째 사진은 위치 없음
            }
        }

        // 가상 아이폰의 Vision은 그림을 구분하지 못해, 가로로 긴 갈색 사진만 전시물이라고 정해 둡니다.
        let look: ScanWorker.Look = { image, isInMuseum in
            let kind = PhotoClassifier.kind(for: try VisionAnalyzer.signals(of: image))
            return (kind, kind != .label && isInMuseum && image.width > image.height)
        }
        let first = Recorder()
        try await ScanWorker(modelContainer: container).scan(look: look) { await first.set($0) }
        // 전시물이 아닌 사진은 시각도 위치도 적지 않는다
        let records = try ModelContext(container).fetch(FetchDescriptor<ScanRecord>())
        XCTAssertGreaterThanOrEqual(records.filter { $0.takenAt == nil }.count, 1)
        XCTAssertTrue(records.allSatisfy { $0.looksLikeArt || $0.kindRaw == PhotoKind.label.rawValue || ($0.takenAt == nil && $0.latitude == nil && $0.longitude == nil && $0.width == 0) })
        let total = await first.last.total
        XCTAssertGreaterThanOrEqual(total, 3)
        let skipped = await first.last.skipped
        XCTAssertEqual(skipped, 0)
        let suggestions = try await ScanWorker(modelContainer: container).suggestions()
        let found = try XCTUnwrap(suggestions.first { $0.museum?.name == museum.name })
        XCTAssertEqual(found.photos.count, 3, "위치 없는 명판도 같은 방문으로 묶는다")

        let second = Recorder()
        try await ScanWorker(modelContainer: container).scan(look: look) { await second.set($0) }
        let again = await second.last.total
        XCTAssertEqual(again, 0, "바뀌지 않은 사진은 다시 분석하지 않는다")

        // "모든 사진 다시 확인하기"는 처음부터 다시 보고, 넘긴 방문은 그대로 둔다
        let third = Recorder(), worker = ScanWorker(modelContainer: container)
        try await worker.scan(again: true, look: look) { await third.set($0) }
        let all = await third.last.total
        XCTAssertEqual(all, total)
        let same = try await worker.suggestions().first { $0.museum?.name == museum.name }
        XCTAssertEqual(same?.photos.count, 3)
        try await worker.setDismissed(found.photos.map(\.id), true)
        try await worker.scan(again: true, look: look) { await third.set($0) }
        let left = try await worker.suggestions()
        XCTAssertFalse(left.contains { $0.museum?.name == museum.name })

        let asset = try XCTUnwrap(AssetLoader.asset(found.photos[0].id))
        let made = await PhotoImport.draft(from: asset)
        var lost = try XCTUnwrap(made)
        lost.assetID = "옛 아이폰의 주소"
        var deleted = lost
        deleted.takenAt = Date(timeIntervalSince1970: 0)
        try await PhotoImport.save([lost, deleted], place: nil, exhibition: nil, in: context)
        let result = try await PhotoRelinker(modelContainer: container).run()
        XCTAssertEqual(result, RelinkResult(relinked: 1, missing: 1))
        let ids = try ModelContext(container).fetch(FetchDescriptor<ArtPhoto>()).compactMap(\.localID)
        XCTAssertTrue(ids.contains(asset.localIdentifier))
    }

    func testModelsAreReadyForCloudKit() {
        for entity in Schema([Place.self, Exhibition.self, Artwork.self, ArtPhoto.self]).entities {
            XCTAssertTrue(entity.uniquenessConstraints.isEmpty, entity.name)
            for attribute in entity.attributes { XCTAssertTrue(attribute.isOptional || attribute.defaultValue != nil, "\(entity.name).\(attribute.name)") }
            for relation in entity.relationships { XCTAssertTrue(relation.isOptional, "\(entity.name).\(relation.name)") }
        }
    }
}

private actor Recorder {
    var last = ScanProgress()
    func set(_ value: ScanProgress) { last = value }
}

import XCTest
@testable import GalleryCore

final class CoreTests: XCTestCase {
    let orsay = Coordinate(latitude: 48.8602, longitude: 2.3268)
    let base = Date(timeIntervalSince1970: 1_754_742_720) // 2025-08-09 14:32 파리

    func photo(_ id: String, _ minutes: Double, _ at: Coordinate? = nil, _ kind: PhotoKind = .art, art: Bool = true) -> ScannedPhoto {
        ScannedPhoto(id: id, takenAt: base.addingTimeInterval(minutes * 60), coordinate: at, kind: kind, looksLikeArt: art)
    }
    func plan(_ photos: [ScannedPhoto]) -> [VisitSuggestion] { VisitPlanner.plan(photos, museums: MuseumDirectory.all) }

    func testClassifier() {
        XCTAssertEqual(PhotoClassifier.kind(for: .init(textCoverage: 0.2, textRegions: 9, artScore: 0)), .label)
        XCTAssertEqual(PhotoClassifier.kind(for: .init(textCoverage: 0.01, textRegions: 9, artScore: 0.5)), .art, "작품 옆의 작은 명판")
        XCTAssertTrue(PhotoClassifier.isDetail(distance: 0.2, seconds: 30))
        XCTAssertFalse(PhotoClassifier.isDetail(distance: 0.2, seconds: 900))
        XCTAssertFalse(PhotoClassifier.isDetail(distance: 0.9, seconds: 30))
    }

    func testBundles() {
        func kinds(_ list: [PhotoKind]) -> [[PhotoKind]] { bundlePhotos(list) { $0 } }
        XCTAssertEqual(kinds([.art, .label, .art, .detail, .label]), [[.art, .label], [.art, .detail, .label]])
        XCTAssertEqual(kinds([.label, .art, .art]), [[.label, .art], [.art]])
        XCTAssertEqual(kinds([.label]), [[.label]])
    }

    func testVisitByGPSAndBorrowedPlace() {
        let visits = plan([photo("a", 0, orsay), photo("위치없음", 20), photo("명판", 21, nil, .label, art: false),
                           photo("셀카", 22, nil, .art, art: false), photo("다음날", 60 * 24, orsay)])
        XCTAssertEqual(visits.count, 2)
        XCTAssertEqual(visits[1].museum?.name, "오르세 미술관")
        XCTAssertEqual(visits[1].photos.map(\.id), ["a", "위치없음", "명판"])
    }

    func testBorrowsFromClosestVisitOnly() {
        let tate = Coordinate(latitude: 51.5076, longitude: -0.0994)
        let visits = plan([photo("오르세", 0, orsay), photo("테이트", 170, tate), photo("x", 120), photo("먼것", 400)])
        XCTAssertEqual(visits.first { $0.museum?.name == "테이트 모던" }?.photos.map(\.id), ["x", "테이트"])
        XCTAssertFalse(visits.flatMap(\.photos).contains { $0.id == "먼것" })
    }

    func testUnknownGalleryAndReceipts() {
        let cafe = Coordinate(latitude: 37.60, longitude: 127.05)
        XCTAssertEqual(plan([photo("1", 0, cafe), photo("2", 5, cafe), photo("3", 6, cafe, .label, art: false)]).first?.photos.count, 3)
        XCTAssertTrue(plan([photo("영수증1", 0, cafe, .label, art: false), photo("영수증2", 5, cafe, .label, art: false)]).isEmpty)
        XCTAssertTrue(plan([photo("미술관 앞 셀카", 0, orsay, .art, art: false)]).isEmpty)
        let far = Coordinate(latitude: 37.70, longitude: 127.05)
        XCTAssertTrue(plan([photo("1", 0, cafe), photo("2", 5, far)]).isEmpty, "떨어진 두 곳을 한 방문으로 합치지 않는다")
    }

    func testPlannerIsFastOnLargeLibrary() {
        let many = (0..<30_000).map { photo("\($0)", Double($0) * 7, $0 % 3 == 0 ? orsay : nil) }
        let start = Date()
        XCTAssertFalse(plan(many).isEmpty)
        XCTAssertLessThan(Date().timeIntervalSince(start), 10)
    }

    func testLocalTime() {
        XCTAssertEqual(DateText.dayTime(base, timeZoneID: "Europe/Paris"), "2025년 8월 9일 (토) 오후 2:32")
        XCTAssertEqual(DateText.dayTime(base, timeZoneID: "Asia/Seoul"), "2025년 8월 9일 (토) 오후 9:32")
        XCTAssertTrue(MuseumDirectory.all.allSatisfy { TimeZone(identifier: $0.timeZoneID ?? "") != nil })
        XCTAssertEqual(Set(MuseumDirectory.all.map(\.id)).count, MuseumDirectory.all.count)
    }

    func testExhibitionPeriod() {
        func day(_ text: String) -> Date { ISO8601DateFormatter().date(from: "\(text)T00:00:00Z")! }
        let summer = (start: Optional(day("2025-07-01")), end: Optional(day("2025-08-09")))
        XCTAssertEqual(exhibitionIndex(on: base, periods: [summer], timeZoneID: "Europe/Paris"), 0, "마지막 날도 포함")
        XCTAssertNil(exhibitionIndex(on: base, periods: [summer, summer], timeZoneID: "Europe/Paris"))
        XCTAssertNil(exhibitionIndex(on: base, periods: [(day("2025-08-10"), day("2025-09-01"))], timeZoneID: "Europe/Paris"))
        let seoul = TimeZone(identifier: "Asia/Seoul")!
        XCTAssertEqual(DateText.period(calendarDay(base, from: seoul), nil), "2025.08.09 –")
    }

    func testDiffAnalyzesOnlyNewAndChanged() {
        let old = Date(timeIntervalSince1970: 1), new = Date(timeIntervalSince1970: 2)
        let known: [String: (modifiedAt: Date?, version: Int)] = ["same": (old, 1), "edited": (old, 1), "gone": (old, 1), "oldVersion": (old, 0)]
        let diff = LibraryDiff(current: [.init(id: "same", modifiedAt: old), .init(id: "edited", modifiedAt: new),
                                         .init(id: "new", modifiedAt: new), .init(id: "oldVersion", modifiedAt: old)], known: known, version: 1)
        XCTAssertEqual(diff.toAnalyze, ["edited", "new", "oldVersion"])
        XCTAssertEqual(diff.gone, ["gone"])
    }

    func testRelinkOnlyWhenCertain() {
        let a = PhotoFingerprint(takenAt: base, width: 4032, height: 3024)!
        let b = PhotoFingerprint(takenAt: base.addingTimeInterval(5), width: 4032, height: 3024)!
        XCTAssertEqual(relink(missing: ["old": a], candidates: ["new": a, "other": b]), ["old": "new"])
        XCTAssertEqual(relink(missing: ["old": a], candidates: ["n1": a, "n2": a]), [:])
        XCTAssertEqual(relink(missing: ["o1": a, "o2": a], candidates: ["n": a]), [:])
        XCTAssertNil(PhotoFingerprint(takenAt: nil, width: 1, height: 1))
    }

    func testLabelParser() {
        XCTAssertEqual(LabelParser.parse("Vincent van Gogh\nDutch, 1853–1890\nSelf-Portrait with Bandaged Ear, 1889\nOil on canvas\nP.1948.SC.175"),
                       ParsedLabel(title: "Self-Portrait with Bandaged Ear", artist: "Vincent van Gogh", year: "1889", medium: "Oil on canvas"))
        XCTAssertEqual(LabelParser.parse("클로드 모네 (1840-1926)\n수련\n1916년\n캔버스에 유채"),
                       ParsedLabel(title: "수련", artist: "클로드 모네", year: "1916년", medium: "캔버스에 유채"))
        XCTAssertEqual(LabelParser.parse("김환기 (1913–1974)\n어디서 무엇이 되어 다시 만나랴\n1970, 코튼에 유채"),
                       ParsedLabel(title: "어디서 무엇이 되어 다시 만나랴", artist: "김환기", year: "1970", medium: "코튼에 유채"))
        let range = LabelParser.parse("The Bedroom, 1888–1889")
        XCTAssertEqual([range.title, range.year, range.artist], ["The Bedroom", "1888–1889", ""])
        XCTAssertEqual(LabelParser.parse(""), ParsedLabel())
    }

    func testFilter() {
        let place = UUID()
        let art = ArtworkFacts(country: "프랑스", city: "파리", placeID: place, day: "2025-08-09", isFavorite: true, searchText: "수련 모네 Water Lilies")
        func check(_ change: (inout ArtworkFilter) -> Void) -> Bool { var f = ArtworkFilter(); change(&f); return f.matches(art) }
        XCTAssertTrue(check { _ in })
        XCTAssertTrue(check { $0.country = "프랑스"; $0.placeID = place; $0.favoritesOnly = true })
        XCTAssertFalse(check { $0.city = "런던" })
        XCTAssertTrue(check { $0.from = "2025-08-09"; $0.to = "2025-08-09" })
        XCTAssertFalse(check { $0.from = "2025-08-10" })
        XCTAssertTrue(check { $0.text = "모네 lilies" })
        XCTAssertFalse(check { $0.text = "모네 해바라기" })
    }

    func testClusters() {
        let points = [orsay, Coordinate(latitude: 48.8606, longitude: 2.3376), Coordinate(latitude: 51.5, longitude: -0.1)]
        XCTAssertEqual(clusterPins(points, radius: 1) { $0 }.map(\.count), [2, 1])
        XCTAssertEqual(clusterPins(points, radius: 0.001) { $0 }.count, 3)
    }

    func testWikipedia() throws {
        let url = try XCTUnwrap(Wikipedia.searchURL("수련 모네 & 정원", language: "ko"))
        XCTAssertEqual(url.host, "ko.wikipedia.org")
        XCTAssertTrue(url.query!.contains("%26"), "특수 문자가 주소를 깨지 않는다")
        let json = #"{"query":{"pages":[{"title":"B","index":2,"extract":"둘","fullurl":"https://ko.wikipedia.org/wiki/B"},{"title":"A","index":1,"extract":"하나","fullurl":"https://ko.wikipedia.org/wiki/A"},{"title":"C","index":3,"extract":"","fullurl":"https://ko.wikipedia.org/wiki/C"}]}}"#
        XCTAssertEqual(try Wikipedia.decode(Data(json.utf8)).map(\.title), ["A", "B"])
        XCTAssertEqual(try Wikipedia.decode(Data(#"{"batchcomplete":true}"#.utf8)).count, 0)
    }

    func testViewingGuideAlwaysHasTips() {
        XCTAssertGreaterThanOrEqual(ViewingGuide.tips(medium: "", period: "").count, 2)
        XCTAssertTrue(ViewingGuide.tips(medium: "Oil on canvas", period: "")[0].contains("물감"))
    }

    func testImportSplitsByPlaceAndDay() {
        let tate = Coordinate(latitude: 51.5076, longitude: -0.0994), cafe = Coordinate(latitude: 37.60, longitude: 127.05)
        func item(_ minutes: Double?, _ at: Coordinate?) -> ImportPhoto { ImportPhoto(id: UUID(), takenAt: minutes.map { base.addingTimeInterval($0 * 60) }, coordinate: at) }
        let a = item(0, orsay), b = item(10, nil), c = item(60 * 24, orsay), d = item(60 * 48, tate), e = item(60 * 72, cafe), f = item(nil, nil), g = item(nil, orsay)
        let groups = groupForImport([f, d, a, c, b, e, g], museums: MuseumDirectory.all)
        XCTAssertEqual(groups.map { $0.museum?.name }, ["오르세 미술관", "오르세 미술관", "테이트 모던", nil, nil])
        XCTAssertEqual(groups.map(\.ids), [[a.id, b.id, g.id], [c.id], [d.id], [e.id], [f.id]])
        XCTAssertEqual(groupForImport([a, f], museums: MuseumDirectory.all).count, 1, "묶음이 하나면 날짜 없는 사진도 거기에")
        XCTAssertEqual(groupForImport([f], museums: []).map(\.ids), [[f.id]])
        XCTAssertTrue(groupForImport([], museums: []).isEmpty)
    }

    func testSpanCrossesPacificWhenShorter() throws {
        let seoul = Coordinate(latitude: 37.5, longitude: 127), newYork = Coordinate(latitude: 40.7, longitude: -74)
        let far = try XCTUnwrap(GeoSpan(covering: [seoul, newYork]))
        XCTAssertEqual(far.longitudeDelta, 159, accuracy: 0.01)
        XCTAssertEqual(far.center.longitude, -153.5, accuracy: 0.01)
        let near = try XCTUnwrap(GeoSpan(covering: [seoul, orsay]))
        XCTAssertEqual(near.center.longitude, (127 + 2.3268) / 2, accuracy: 0.01)
        XCTAssertEqual(try XCTUnwrap(GeoSpan(covering: [seoul])).longitudeDelta, 0, accuracy: 0.001)
        XCTAssertNil(GeoSpan(covering: []))
    }

    func testLabelMergeRejectsInventedText() {
        let text = "Water Lilies\nClaude Monet\nOil on canvas"
        let merged = LabelParser.merge(ParsedLabel(title: "Water Lilies", artist: "Claude  Monet", year: "1906", medium: ""),
                                       rules: ParsedLabel(title: "x", artist: "y", year: "", medium: "Oil on canvas"), source: text)
        XCTAssertEqual(merged, ParsedLabel(title: "Water Lilies", artist: "Claude  Monet", year: "", medium: "Oil on canvas"))
    }

    func testCatalogWorkText() {
        let work = CatalogWork(id: "Q1", title: "수련", originalTitle: "Water Lilies", artist: "클로드 모네", year: "1906년", language: "ko", article: "수련 (모네)")
        XCTAssertEqual(work.fullTitle, "수련 (Water Lilies)")
        XCTAssertEqual(work.factSentences, "클로드 모네의 1906년 작품입니다.")
        XCTAssertEqual(work.url?.host, "ko.wikipedia.org")
        XCTAssertEqual(CatalogWork(id: "Q2", title: "x").url?.absoluteString, "https://www.wikidata.org/wiki/Q2")
    }
}

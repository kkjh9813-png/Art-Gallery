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
        XCTAssertEqual(PhotoClassifier.kind(for: .init(textCoverage: 0.2, textRegions: 9)), .label)
        XCTAssertEqual(PhotoClassifier.kind(for: .init(textCoverage: 0.01, textRegions: 9)), .art, "작품 옆의 작은 명판")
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

    func testOnlyExhibitsAreSuggested() {
        let visits = plan([photo("그림", 0, orsay), photo("친구", 1, orsay, art: false), photo("명판", 2, orsay, .label, art: false),
                           photo("카페 영수증", 90, orsay, .label, art: false), photo("점심", 91, orsay, art: false)])
        XCTAssertEqual(visits.flatMap(\.photos).map(\.id), ["그림", "명판"], "미술관 안에서 찍었어도 전시물과 그 명판만")
        XCTAssertEqual(VisitPlanner.exhibits(in: [photo("명판 먼저", 0, orsay, .label, art: false), photo("그림", 5, orsay)]).count, 2)
    }

    func testSkippedVisitStaysAway() {
        let orsay = MuseumDirectory.all.first { $0.name == "오르세 미술관" }!.coordinate
        func photo(_ id: String, _ minutes: Double, _ point: Coordinate?) -> ScannedPhoto {
            ScannedPhoto(id: id, takenAt: Date(timeIntervalSince1970: 1_754_742_720 + minutes * 60), coordinate: point, kind: .art, looksLikeArt: true)
        }
        func left(_ photos: [ScannedPhoto], saved: Set<String> = [], skipped: Set<String> = []) -> [[String]] {
            VisitPlanner.pending(photos, saved: saved, skipped: skipped, museums: MuseumDirectory.all).map { $0.photos.map(\.id) }
        }
        let visit = [photo("a", 0, orsay), photo("b", 5, orsay)]
        XCTAssertEqual(left(visit), [["a", "b"]])
        XCTAssertEqual(left(visit, skipped: ["a", "b"]), [])
        XCTAssertEqual(left(visit + [photo("새로 찾은 사진", 8, orsay)], skipped: ["a", "b"]), [], "넘긴 방문에 사진이 더해져도 다시 묻지 않는다")
        XCTAssertEqual(left(visit + [photo("다음 날", 1440, orsay)], skipped: ["a", "b"]), [["다음 날"]], "다른 날은 새 방문이다")
        XCTAssertEqual(left(visit + [photo("c", 8, orsay)], saved: ["a"], skipped: ["b"]), [["c"]], "저장한 방문은 새 사진만 묻는다")
        XCTAssertEqual(left([photo("x", 0, nil), photo("y", 5, nil), photo("z", 9, nil)], skipped: ["x", "y"]), [], "어디인지 모르는 방문도")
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
        let work = CatalogWork(id: "Q1", title: "수련", originalTitle: "Water Lilies", artist: "클로드 모네", year: "1906년")
        XCTAssertEqual(work.fullTitle, "수련 (Water Lilies)")
        XCTAssertEqual(work.factSentences, "클로드 모네의 1906년 작품입니다.")
    }

    func testWikidataDetails() throws {
        let json = """
        {"results":{"bindings":[{"i":{"value":"http://www.wikidata.org/entity/Q12418"},"ko":{"value":"모나리자"},"en":{"value":"Mona Lisa"},"artist":{"value":"레오나르도 다 빈치"},
        "date":{"value":"1503-01-01T00:00:00Z"},"precision":{"value":"8"},"medium":{"value":"유채|캔버스"},"enwiki":{"value":"https://en.wikipedia.org/wiki/Mona_Lisa"}}]}}
        """
        let work = try XCTUnwrap(Wikidata.decodeDetails(Data(json.utf8)).first)
        XCTAssertEqual([work.id, work.fullTitle, work.year, work.medium, work.language, work.article], ["Q12418", "모나리자 (Mona Lisa)", "1500년대", "캔버스에 유채", "en", "Mona Lisa"])
        XCTAssertEqual(Wikidata.year("-0100-01-01T00:00:00Z", precision: 9), "기원전 100년")
        XCTAssertEqual(Wikidata.year("1501-01-01T00:00:00Z", precision: 7), "16세기")
        XCTAssertNil(Wikidata.detailURL(["} DROP"]))
        XCTAssertEqual(Wikidata.thumbnailURL(file: "Origin-of-the-World.jpg", md5: "3f00")?.absoluteString,
                       "https://thumb.wikimedia.org/wikipedia/commons/thumb/3/3f/Origin-of-the-World.jpg/330px-Origin-of-the-World.jpg")
    }

    func testMeaningsComeFromTheArticle() throws {
        let article = """
        시험 그림은 1500년에 그린 작품이다.
        == 소장 내력 ==
        왕이 샀다.
        === 묘사 ===
        이 거울은 재산을 상징한다고 적힌 장부가 있다.
        == 묘사 ==
        방 한가운데 두 사람이 서 있다.
        === 상징 ===
        발치의 개는 부부의 충실함을 상징한다. 창가의 과일은 부유함을 나타낸다는 해석이 있다.
        == 각주 ==
        상징에 관한 책.
        """
        let text = Meanings.excerpt(article, length: 500)
        XCTAssertTrue(text.hasPrefix("발치의 개는"), "상징을 다룬 곳을 먼저")
        XCTAssertTrue(text.contains("두 사람"))
        XCTAssertFalse(text.contains("장부") || text.contains("책"), "소장 내력과 각주는 뺀다")
        XCTAssertEqual(Meanings.excerpt("첫머리뿐인 글", length: 3), "첫머리")
        XCTAssertLessThanOrEqual(Meanings.excerpt(article, length: 20).count, 21)

        XCTAssertEqual(Meanings.sentences(in: text).count, 2)
        let real = Meanings.Part(name: "개", meaning: "충실함을 뜻합니다.", quote: "개는 부부의 충실함을 상징한다")
        let invented = Meanings.Part(name: "모자", meaning: "권력을 뜻합니다.", quote: "모자는 왕의 권력을 상징한다")
        XCTAssertEqual(Meanings.grounded([real, invented, real], in: text).map(\.line), ["개: 충실함을 뜻합니다."], "지어낸 뜻과 겹친 것은 버린다")
        XCTAssertEqual(Meanings.commonSymbols(for: ["Skull", "사람", "table"]).count, 1)

        let page = try XCTUnwrap(URL(string: "https://ko.wikipedia.org/wiki/%EC%8B%9C%EB%85%80%EB%93%A4"))
        XCTAssertTrue(try XCTUnwrap(Wikipedia.fullTextURL(of: page)).absoluteString.contains("titles=%EC%8B%9C%EB%85%80%EB%93%A4"))
        XCTAssertNil(Wikipedia.fullTextURL(of: URL(string: "https://example.com/wiki/A")!))
    }

    func testKoreanExhibitions() throws {
        let busan = MuseumDirectory.all.first { $0.name == "부산현대미술관" }!
        let day = ISO8601DateFormatter().date(from: "2025-06-15T03:00:00Z")!
        let url = try XCTUnwrap(CultureInfo.listURL(.around(busan.coordinate!), from: day, to: day, page: 1, key: " ab%2Bc%3D%3D\n")?.absoluteString)
        XCTAssertTrue(url.hasSuffix("&serviceKey=ab%2Bc%3D%3D"), url)
        XCTAssertEqual(CultureInfo.listURL(.everywhere, from: day, to: day, page: 1, key: "ab+c==")?.absoluteString.hasSuffix("&serviceKey=ab%2Bc%3D%3D"), true)
        XCTAssertTrue(url.contains("realmCode=D000&from=20250615&to=20250615"), url)
        XCTAssertNil(CultureInfo.listURL(.everywhere, from: day, to: day, page: 1, key: " "))

        func item(_ title: String, _ start: String, _ end: String, _ place: String, _ realm: String = "전시", x: String = "128.9427422591895", y: String = "35.10921642590141") -> String {
            "<item><title>\(title)</title><startDate>\(start)</startDate><endDate>\(end)</endDate><place>\(place)</place><realmName>\(realm)</realmName><gpsX>\(x)</gpsX><gpsY>\(y)</gpsY></item>"
        }
        func read(_ items: String...) throws -> [FoundExhibition] {
            try CultureInfo.decode(Data("<response><header><resultCode>00</resultCode></header><body><totalCount>9</totalCount><items>\(items.joined())</items></body></response>".utf8)).shows
        }
        let special = item("기획전 &amp;lt;물&amp;gt;", "20250601", "20250615", "부산현대미술관")
        let long = item("오래 여는 전시", "20180616", "20251231", "부산현대미술관")
        let one = ExhibitionListing.pick(try read(special, item("지난 전시", "20250101", "20250614", "부산현대미술관"), item("연극", "20250601", "20250630", "부산현대미술관", "연극"),
                                                  item("날짜 이상", "20259999", "20250630", "부산현대미술관")), on: day, at: busan)
        XCTAssertEqual(one.best?.title, "기획전 <물>")
        XCTAssertEqual(one.best?.period, "2025.06.01 – 2025.06.15")
        XCTAssertEqual(one.all.count, 1)
        let two = ExhibitionListing.pick(try read(long, special), on: day, at: busan)
        XCTAssertNil(two.best, "둘이면 사용자가 고른다")
        XCTAssertEqual(two.all.first?.title, "기획전 <물>")
        XCTAssertNil(ExhibitionListing.pick(try read(long), on: day, at: busan).best, "상설전은 저절로 고르지 않는다")
        XCTAssertTrue(ExhibitionListing.pick(try read(item("연도 오류", "20080122", "22080413", "부산현대미술관")), on: day, at: busan).all.isEmpty)
        XCTAssertNil(ExhibitionListing.pick(try read(item("옆 건물", "20250601", "20250630", "을숙도문화회관")), on: day, at: busan).best)
        let far = try read(item("다른 지점", "20250601", "20250630", "부산현대미술관 분관", x: "129.2", y: "35.3"))
        XCTAssertTrue(ExhibitionListing.pick(far, on: day, at: busan).all.isEmpty)

        let refused = "<OpenAPI_ServiceResponse><cmmMsgHeader><errMsg>SERVICE_KEY_IS_NOT_REGISTERED_ERROR</errMsg><returnReasonCode>30</returnReasonCode></cmmMsgHeader></OpenAPI_ServiceResponse>"
        XCTAssertThrowsError(try CultureInfo.decode(Data(refused.utf8))) { XCTAssertEqual($0 as? CultureInfo.Failure, .badKey) }
        XCTAssertThrowsError(try CultureInfo.decode(Data("Unauthorized".utf8))) { XCTAssertEqual($0 as? CultureInfo.Failure, .unreadable) }
        XCTAssertThrowsError(try CultureInfo.decode(Data("<html><body>점검 중</body></html>".utf8)))
    }

    func testPosterText() {
        let leeum = MuseumDirectory.all.first { $0.name == "리움미술관" }!
        let day = ISO8601DateFormatter().date(from: "2025-06-15T03:00:00Z")!
        func read(_ lines: (String, Double)...) -> [PosterReading] {
            var top = 0.05
            return PosterText.read(lines.map { line in defer { top += line.1 * 1.3 }; return TextLine(line.0, height: line.1, top: top) }, on: day, at: leeum)
        }
        let poster = read(("리움미술관", 0.05), ("빛을 그린", 0.12), ("사람들", 0.11), ("2025. 6. 1.(일) ~ 9. 30.(화)", 0.03), ("관람시간 10:00-18:00", 0.02), ("주최 어느 문화재단", 0.02))
        XCTAssertEqual(poster.first?.title, "빛을 그린 사람들")
        XCTAssertEqual(poster.first?.period, "2025.06.01 – 2025.09.30")
        let ticket = read(("입장권", 0.08), ("성인 18,000원", 0.07), ("푸른 밤의 기록", 0.05), ("2025.06.15", 0.03))
        XCTAssertEqual(ticket.map(\.title), ["푸른 밤의 기록"])
        XCTAssertNil(ticket.first?.start)
        XCTAssertEqual(read(("이번 전시 《먼 곳의 정원》은 작가의 초기 작업을 소개한다.", 0.03)).first?.title, "먼 곳의 정원")
        XCTAssertEqual(read(("전시명: 고요한 방 기간: 2025.5.1~2025.7.1", 0.03)).first?.title, "고요한 방")

        // 전시 안내가 아닌 것
        XCTAssertTrue(read(("Claude Monet (1840-1926)", 0.09), ("Water Lilies", 0.09), ("1916", 0.09), ("Oil on canvas", 0.09)).isEmpty)
        XCTAssertTrue(read(("김환기", 0.05), ("《산월》", 0.05), ("1958, 캔버스에 유채", 0.04)).isEmpty)
        XCTAssertTrue(read(("다음 전시", 0.1), ("겨울 이야기", 0.1), ("2025.12.1 – 2026.2.28", 0.04)).isEmpty, "찍은 날에 열리지 않은 전시")

        func period(_ text: String) -> String { PosterText.periods(in: text).first.map { DateText.period($0.start, $0.end) } ?? "" }
        XCTAssertEqual(period("2024년 12월 20일(금) – 3월 2일(일)"), "2024.12.20 – 2025.03.02")
        XCTAssertEqual(period("June 1 – September 30, 2025"), "2025.06.01 – 2025.09.30")
        XCTAssertEqual(period("12 Dec 2024 to 2 March 2025"), "2024.12.12 – 2025.03.02")
        XCTAssertEqual(period("25.06.01-25.09.30"), "2025.06.01 – 2025.09.30")
        XCTAssertEqual(period("10.01 - 12.31, 2025"), "2025.10.01 – 2025.12.31")
        XCTAssertEqual(period("10.30 - 18.30"), "")
        XCTAssertEqual(period("1888-1889"), "")
        XCTAssertEqual(PosterText.merge([[.init(title: "가 나")], [.init(title: "가나", start: day, end: day)], [.init(title: "다")]]).map(\.title), ["가나", "다"])
    }

    func testPostersDivideVisit() {
        func poster(_ title: String, _ end: Double) -> PosterReading { PosterReading(title: title, start: Date(timeIntervalSince1970: 0), end: Date(timeIntervalSince1970: end * 86_400)) }
        let a = poster("빛", 90), misread = poster("빚", 90), b = poster("밤", 60)
        func parts(_ photos: [PosterReading?]) -> [[Int]] { PosterText.divide(photos).map(\.photos) }
        func names(_ photos: [PosterReading?]) -> [[String]] { PosterText.divide(photos).map { $0.posters.map(\.title) } }
        XCTAssertEqual(parts([nil, a, nil, misread, nil]), [[0, 1, 2, 3, 4]], "포스터보다 먼저 찍은 사진도, 조금 다르게 읽은 포스터도 같은 전시회")
        XCTAssertEqual(parts([a, nil, nil, b, nil]), [[0, 1, 2], [3, 4]])
        XCTAssertEqual(names([a, nil, nil, b, nil]), [["빛"], ["밤"]])
        XCTAssertEqual(parts([a, nil, b, nil, a, nil]), [[0, 1, 4, 5], [2, 3]], "돌아온 전시회는 합친다")
        XCTAssertEqual(names([a, b, nil]), [["빛", "밤"]], "어느 쪽인지 모르면 둘 다 후보")
        XCTAssertEqual(parts([a, nil, b]), [[0, 1, 2]], "나오는 길의 포스터는 나누지 않는다")
        XCTAssertEqual(names([a, nil, b]), [["빛"]])
        XCTAssertEqual(parts([nil, nil]), [[0, 1]])
        XCTAssertTrue(parts([]).isEmpty)
    }

    func testForeignExhibitions() throws {
        let orsay = MuseumDirectory.all.first { $0.name == "오르세 미술관" }!
        XCTAssertNil(Wikidata.exhibitionsURL(near: orsay.coordinate!, day: "2025\" } DROP"))
        let json = #"{"results":{"bindings":[{"i":{"value":"x"},"en":{"value":"Show"},"start":{"value":"2025-03-25T00:00:00Z"},"end":{"value":"2025-07-20T00:00:00Z"}}]}}"#
        let shows = try Wikidata.decodeExhibitions(Data(json.utf8), at: orsay)
        XCTAssertEqual(ExhibitionListing.pick(shows, on: ISO8601DateFormatter().date(from: "2025-07-20T10:00:00Z")!, at: orsay).best?.title, "Show")
        XCTAssertNil(ExhibitionListing.pick(shows, on: ISO8601DateFormatter().date(from: "2025-07-21T10:00:00Z")!, at: orsay).best)
    }

    func testArticleMustNameTheArtist() {
        let article = WikiArticle(title: "해바라기 (그림)", summary: "빈센트 반 고흐가 그린 정물화 연작이다.", url: URL(string: "https://ko.wikipedia.org")!)
        XCTAssertTrue(Wikipedia.isAbout(article, title: "해바라기 (Sunflowers)", artist: "빈센트 반 고흐"))
        XCTAssertFalse(Wikipedia.isAbout(article, title: "해바라기", artist: "김환기"))
        XCTAssertFalse(Wikipedia.isAbout(article, title: "해바라기", artist: ""))
        XCTAssertFalse(Wikipedia.isAbout(article, title: "붓꽃", artist: "빈센트 반 고흐"))
    }

    func testConfidentMatch() {
        XCTAssertTrue(confidentMatch([0.4, 0.6], limit: 0.6, gap: 0.1))
        XCTAssertFalse(confidentMatch([0.4, 0.45], limit: 0.6, gap: 0.1))
        XCTAssertFalse(confidentMatch([], limit: 0.6, gap: 0.1))
    }
}

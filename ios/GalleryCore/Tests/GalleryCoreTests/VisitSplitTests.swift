import XCTest
@testable import GalleryCore

final class VisitSplitTests: XCTestCase {
    let renoir = "Renoir et l'amour. La modernité heureuse (1865-1885)"
    let base = Date(timeIntervalSince1970: 1_780_000_000)

    func photo(_ minutes: Double, _ artist: String? = nil, year: Int? = nil, owned: Bool? = nil, _ change: (inout SplitPhoto) -> Void = { _ in }) -> SplitPhoto {
        var made = SplitPhoto(takenAt: base.addingTimeInterval(minutes * 60))
        made.artists = artist.map { [$0] } ?? []
        made.year = year
        made.isOwned = owned
        change(&made)
        return made
    }

    /// 오르세에서 르누아르 특별전과 상설을 같은 날 본 경우
    func testOrsayAndRenoirSameDay() {
        let photos = [photo(0, "Pierre-Auguste Renoir", year: 1876, owned: true), photo(3), photo(6, "Pierre-Auguste Renoir", year: 1883),
                      photo(40, "Vincent van Gogh", owned: true), photo(43), photo(46, "Claude Monet", owned: true), photo(50, "Pierre-Auguste Renoir", year: 1919, owned: true)]
        let result = VisitSplit.split(photos, shows: [renoir], visited: [])
        XCTAssertEqual(result.map(\.place), [.show(0), .show(0), .show(0), .permanent, .permanent, .permanent, .permanent])
        XCTAssertEqual(result.map(\.needsCheck), [false, false, false, false, false, false, true])
    }

    func testKoreanTitle() {
        let result = VisitSplit.split([photo(0, "오귀스트 르누아르"), photo(2, "클로드 모네")], shows: ["르누아르: 사랑의 화가"], visited: [])
        XCTAssertEqual(result.map(\.place), [.show(0), .permanent])
    }

    func testNothingIsForcedWithoutClues() {
        // 전시회에 갔다는 단서가 없으면 나누지 않습니다.
        XCTAssertEqual(VisitSplit.split([photo(0, "Claude Monet", owned: true), photo(2)], shows: [renoir], visited: []).map(\.place), [nil, nil])
        XCTAssertEqual(VisitSplit.split([photo(0)], shows: [], visited: []).map(\.place), [nil])
        // 특별전만 본 날
        XCTAssertEqual(VisitSplit.split([photo(0), photo(2, "Pierre-Auguste Renoir")], shows: [renoir], visited: [0]).map(\.place), [.show(0), .show(0)])
    }

    func testThemeShowKeepsOtherArtists() {
        let title = "Paris 1874, inventer l'impressionnisme"
        let result = VisitSplit.split([photo(0) { $0.poster = 0 }, photo(2, "Claude Monet") { $0.shownAt = [0] }, photo(4, "Edgar Degas", owned: false), photo(60, "Jean-François Millet", owned: true)], shows: [title], visited: [0])
        XCTAssertEqual(result.map(\.place), [.show(0), .show(0), .show(0), .permanent])
        XCTAssertTrue(result[3].needsCheck)
        // 여러 작가를 다루는 전시는 이름에 작가가 있어도 작가 전시로 보지 않습니다.
        XCTAssertFalse(VisitSplit.isSolo("모네에서 세잔까지"))
        XCTAssertFalse(VisitSplit.isSolo("Van Gogh and His Friends"))
    }

    func testSignsAndPosters() {
        // 상설 안내판 뒤부터는 상설, 포스터 앞의 사진은 포스터를 따라가지 않습니다.
        let result = VisitSplit.split([photo(0) { $0.isPermanentSign = true }, photo(1), photo(30), photo(31) { $0.poster = 0 }, photo(32)], shows: ["빛의 거장"], visited: [0])
        XCTAssertEqual(result.map(\.place), [.permanent, .permanent, .permanent, .show(0), .show(0)])
        XCTAssertTrue(result[2].needsCheck)
        XCTAssertTrue(VisitSplit.isPermanentSign("2층 상설전시관"))
        XCTAssertTrue(VisitSplit.isPermanentSign("Collections permanentes"))
        XCTAssertFalse(VisitSplit.isPermanentSign("1층 특별전 2층 상설전시"))
    }

    func testArtistNames() {
        XCTAssertTrue(VisitSplit.isNamed("빈센트 반 고흐", in: "고흐의 마지막 날들"))
        XCTAssertTrue(VisitSplit.isNamed("Paul Cézanne", in: "CEZANNE au Jas de Bouffan"))
        XCTAssertFalse(VisitSplit.isNamed("Claude Monet", in: "Money and Art"))
        XCTAssertFalse(VisitSplit.isNamed("클로드 모네", in: "기억의 모네타")) // 낱말 앞부분이 같아 헷갈리는 예
    }

    func testOriginalTitle() {
        func title(_ labels: String, _ titles: String = "", native: String = "", spoken: String = "") -> String { Wikidata.originalTitle(labels: labels, titles: titles, native: native, spoken: spoken) }
        XCTAssertEqual(title("en:The Balcony\nfr:Le Balcon", spoken: "fr"), "Le Balcon")
        XCTAssertEqual(title("en:The Kiss\nde:Der Kuss", spoken: "de"), "Der Kuss")
        XCTAssertEqual(title("en:Guernica\nes:Guernica", spoken: "ca\nes\nfr"), "Guernica")
        XCTAssertEqual(title("en:Tournesols\nfr:Les Tournesols\nnl:Zonnebloemen", "nl:Zonnebloemen", spoken: "fr\nnl"), "Zonnebloemen")
        XCTAssertEqual(title("en:Whistler's Mother\nfr:La Mère", spoken: "en"), "Whistler's Mother")
        XCTAssertEqual(title("ko:수련"), "")
    }

    func testSearchIsPlainText() throws {
        let url = try XCTUnwrap(Wikidata.searchURL("르누아르 \"} DROP { 그네"))
        let query = try XCTUnwrap(URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == "query" }?.value)
        XCTAssertTrue(query.contains("르누아르 DROP 그네 haswbstatement"))
        XCTAssertNil(Wikidata.searchURL("\"{}"))
        // 실제 질의를 확인할 수 있게 남깁니다.
        for made in [url, Wikidata.detailURL(["Q219831", "Q698487", "Q45585"]), Wikidata.artistsURL(near: Coordinate(latitude: 48.8602, longitude: 2.3268)),
                     Wikidata.worksURL(by: ["Q39931"], limit: 300), Wikidata.shownURL(["Q698487", "Q12418"], in: ["Q131929252"]), Wikidata.searchURL("르누아르 그네"), Wikidata.searchURL("Renoir swing")] { print("QUERY", made?.absoluteString ?? "nil") }
    }
}

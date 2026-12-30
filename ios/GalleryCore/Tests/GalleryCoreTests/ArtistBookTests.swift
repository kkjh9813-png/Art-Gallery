import XCTest
@testable import GalleryCore

final class ArtistBookTests: XCTestCase {
    let book = ArtistBook([["오귀스트 르누아르", "Pierre-Auguste Renoir"], ["클로드 모네", "Claude Monet"], ["에두아르 마네", "Édouard Manet"], ["Pieter Brueghel the Elder"], ["Jan Brueghel"], ["Pieter Brueghel"]])

    func testSamePersonInDifferentSpellings() {
        XCTAssertEqual(Set(["오귀스트 르누아르", "Pierre-Auguste Renoir", "Auguste Renoir", "RENOIR", "르누아르", "Pierre-Auguste Renoir (1841-1919)", "Auguste Renoir, 1841–1919"].map(book.id)).count, 1)
        XCTAssertEqual(book.names(of: "Auguste Renoir").main, "오귀스트 르누아르")
        XCTAssertEqual(book.names(of: "르누아르").other, "Pierre-Auguste Renoir")
        XCTAssertNotEqual(book.id(of: "Monet"), book.id(of: "Manet"))
        XCTAssertEqual(book.id(of: "Edouard Manet"), book.id(of: "에두아르 마네"))
    }

    func testFullNameIsOriginalThenKorean() throws {
        XCTAssertEqual(["르누아르", "Pieter Brueghel the Elder", "홍길동", "작자 미상", ""].map(book.fullName), ["Pierre-Auguste Renoir (오귀스트 르누아르)", "Pieter Brueghel the Elder", "홍길동", "작자 미상", ""])
        let json = #"{"results":{"bindings":[{"i":{"value":"http://w/entity/Q5586"},"labels":{"value":"ja:葛飾北斎\nko:가쓰시카 호쿠사이\nen:Katsushika Hokusai"},"spoken":{"value":"ja"}},{"i":{"value":"http://w/entity/Q296"},"labels":{"value":"mul:Claude Monet\nko:클로드 모네"}}]}}"#
        let artists = ArtistBook(try Wikidata.decodeArtistNames(Data(json.utf8)).map(\.names))
        XCTAssertEqual(["Hokusai", "Katsushika Hokusai", "Monet"].map(artists.fullName), ["葛飾北斎 (가쓰시카 호쿠사이)", "葛飾北斎 (가쓰시카 호쿠사이)", "Claude Monet (클로드 모네)"])
        XCTAssertNil(Wikidata.artistNamesURL(["x"]))
    }

    /// 여럿이 함께 만든 작품에서 서로 다른 사람의 이름을 짝짓지 않는다
    func testSharedWorkKeepsOneName() throws {
        func work(_ creators: String) throws -> CatalogWork {
            let json = #"{"results":{"bindings":[{"i":{"value":"http://w/entity/Q1"},"ko":{"value":"그림"},"artist":{"value":"페테르 파울 루벤스"},"artistEN":{"value":"Jan Brueghel"},"artistLabels":{"value":"nl:Jan Brueghel"},"spoken":{"value":"nl"},"creators":{"value":"\#(creators)"}}]}}"#
            return try XCTUnwrap(Wikidata.decodeDetails(Data(json.utf8)).first)
        }
        XCTAssertEqual(try work("Q1\\nQ2").caption, "페테르 파울 루벤스")
        XCTAssertEqual(try work("Q2").caption, "Jan Brueghel (페테르 파울 루벤스)")
        XCTAssertEqual(try work("Q1\\nQ2").artistNames, ["페테르 파울 루벤스"])
    }

    func testDoubtfulNamesStayApart() {
        // 같은 성이 여럿이면 성만으로 묶지 않는다
        XCTAssertNotEqual(book.id(of: "Brueghel"), book.id(of: "Jan Brueghel"))
        XCTAssertNotEqual(book.id(of: "Jean Renoir"), book.id(of: "Auguste Renoir"))
        XCTAssertEqual(book.names(of: "홍길동").main, "홍길동")
        XCTAssertEqual(["", "작자 미상", "Unknown artist", "(1900)"].map(book.id), ["", "", "", ""])
    }

    func testListsAreJoined() {
        var book = ArtistBook([["Claude Monet"]])
        book.add(["클로드 모네", "Claude Monet"])
        XCTAssertEqual(book.id(of: "클로드 모네"), book.id(of: "Claude Monet"))
    }
}

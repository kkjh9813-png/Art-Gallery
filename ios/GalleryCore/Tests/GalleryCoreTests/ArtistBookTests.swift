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

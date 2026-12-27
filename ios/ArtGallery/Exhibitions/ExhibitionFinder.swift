// 찍은 날과 미술관으로 전시회를 찾습니다. 한국은 문화포털(본인 인증키), 다른 나라는 위키데이터.
import Foundation
import GalleryCore

struct ExhibitionFinder: Sendable {
    typealias Fetch = @Sendable (URL) async throws -> Data
    private static let korea = "대한민국"

    var key: String? = ServiceKey.load()
    var fetch: Fetch = { try await WebClient.get($0) }

    /// 이 장소를 찾아볼 수 있는지. 직접 등록한 장소는 집일 수도 있어 위치를 밖으로 보내지 않습니다.
    func canSearch(_ museum: Museum?) -> Bool {
        guard ArtworkCatalog.isOn, let known = ArtworkCatalog.publicMuseum(near: museum?.coordinate) else { return false }
        return known.country != Self.korea || key != nil
    }

    func find(at museum: Museum, on date: Date) async throws -> (best: FoundExhibition?, all: [FoundExhibition]) {
        guard canSearch(museum), let known = ArtworkCatalog.publicMuseum(near: museum.coordinate), let point = known.coordinate else { return (nil, []) }
        guard known.country == Self.korea else {
            guard let url = Wikidata.exhibitionsURL(near: point, day: dayKey(date, timeZoneID: known.timeZoneID)) else { return (nil, []) }
            return ExhibitionListing.pick(try Wikidata.decodeExhibitions(await fetch(url), at: known), on: date, at: known)
        }
        // 그날로 먼저 찾고, 없으면 앞뒤 1년과 장소 이름으로 넓혀 찾은 뒤 앱에서 날짜를 맞춥니다.
        let year: TimeInterval = 365 * 86_400
        let tries: [(CultureInfo.Area, TimeInterval)] = [(.around(point), 0), (.around(point), year), (.place(known.name), year)]
        for (area, margin) in tries {
            let found = ExhibitionListing.pick(try await korean(area, from: date - margin, to: date + margin), on: date, at: known)
            if !found.all.isEmpty { return found }
        }
        return (nil, [])
    }

    private func korean(_ area: CultureInfo.Area, from: Date, to: Date) async throws -> [FoundExhibition] {
        var shows: [FoundExhibition] = []
        for page in 1...5 {
            guard let key, let url = CultureInfo.listURL(area, from: from, to: to, page: page, key: key) else { break }
            let result = try CultureInfo.decode(try await fetch(url))
            shows += result.shows
            if result.count < CultureInfo.pageSize { break }
        }
        return shows
    }

    // MARK: 설정에서 인증키 확인

    enum KeyCheck: Equatable { case past(String), currentOnly, empty }

    /// 이미 끝난 전시회(부산현대미술관, 2025년 6월)로 지난 전시까지 나오는지 함께 확인합니다.
    func checkKey(now: Date = .now) async throws -> KeyCheck {
        if let busan = MuseumDirectory.all.first(where: { $0.name == "부산현대미술관" }), let day = ISO8601DateFormatter().date(from: "2025-06-15T03:00:00Z"),
           let old = try await find(at: busan, on: day).all.first { return .past(old.title) }
        return try await korean(.everywhere, from: now, to: now).isEmpty ? .empty : .currentOnly
    }

    static func explain(_ error: Error) -> String {
        switch error {
        case CultureInfo.Failure.badKey: "인증키가 맞지 않아요. 활용신청이 승인됐는지, 키를 끝까지 붙여 넣었는지 확인해 주세요. 방금 신청했다면 한두 시간 뒤에 될 수 있어요."
        case let error as URLError where error.code == .userAuthenticationRequired: explain(CultureInfo.Failure.badKey)
        case CultureInfo.Failure.tooMany: "오늘 쓸 수 있는 횟수를 다 썼어요. 내일 다시 해 주세요."
        case CultureInfo.Failure.service(let text): "문화포털에서 이렇게 알려 왔어요: \(text)"
        case is URLError: "인터넷에 연결하지 못했어요. 잠시 뒤 다시 해 주세요."
        default: "문화포털의 답을 읽지 못했어요. 잠시 뒤 다시 해 주세요."
        }
    }
}

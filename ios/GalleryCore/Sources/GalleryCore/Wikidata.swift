import Foundation

/// 위키데이터에서 작품 목록과 세부 정보를 얻습니다. 보내는 것은 미술관 위치(공개된 좌표)와 작품 번호뿐이며 사진은 보내지 않습니다.
public struct CatalogEntry: Codable, Hashable, Sendable {
    public var id: String
    public var file: String    // 위키미디어 공용의 그림 파일 이름

    public init(id: String, file: String) { self.id = id; self.file = file }
    public init(from decoder: Decoder) throws {
        var row = try decoder.unkeyedContainer()
        id = try row.decode(String.self)
        file = try row.decode(String.self)
    }
    public func encode(to encoder: Encoder) throws {
        var row = encoder.unkeyedContainer()
        try row.encode(id)
        try row.encode(file)
    }
}

public enum Wikidata {
    /// 이 미술관(반경 350m)이 소장한 작품. 널리 알려진 순서입니다.
    public static func collectionURL(near point: Coordinate, limit: Int) -> URL? {
        // 100m쯤으로 뭉뚱그려 보냅니다.
        let place = String(format: "Point(%.3f %.3f)", locale: Locale(identifier: "en_US_POSIX"), point.longitude, point.latitude)
        return url("""
            SELECT ?i (SAMPLE(?p) AS ?img) (MAX(?k) AS ?n) WHERE {
            SERVICE wikibase:around { ?m wdt:P625 ?l . bd:serviceParam wikibase:center "\(place)"^^geo:wktLiteral ; wikibase:radius "0.35" . }
            ?i wdt:P195 ?m; wdt:P18 ?p; wikibase:sitelinks ?k . } GROUP BY ?i ORDER BY DESC(?n) LIMIT \(limit)
            """)
    }

    public static func detailURL(_ ids: [String]) -> URL? {
        let list = ids.filter(isID).map { "wd:\($0)" }.joined(separator: " ")
        guard !list.isEmpty else { return nil }
        func label(_ from: String, _ name: String) -> String {
            "OPTIONAL { \(from) . OPTIONAL { ?x\(name) rdfs:label ?k\(name) FILTER(LANG(?k\(name))=\"ko\") } OPTIONAL { ?x\(name) rdfs:label ?e\(name) FILTER(LANG(?e\(name)) IN (\"en\",\"mul\")) } }"
        }
        return url("""
            SELECT ?i (SAMPLE(?k) AS ?ko) (SAMPLE(?e) AS ?en) (SAMPLE(?x) AS ?any) (SAMPLE(?kA) AS ?artist) (SAMPLE(?eA) AS ?artistEN) (SAMPLE(?t) AS ?date) (SAMPLE(?pr) AS ?precision)
            (GROUP_CONCAT(DISTINCT ?kM; separator="|") AS ?medium) (SAMPLE(?kS) AS ?movement) (SAMPLE(?kC) AS ?collection) (SAMPLE(?eC) AS ?collectionEN) (SAMPLE(?kw) AS ?kowiki) (SAMPLE(?ew) AS ?enwiki) WHERE {
            VALUES ?i { \(list) }
            OPTIONAL { ?i rdfs:label ?k FILTER(LANG(?k)="ko") } OPTIONAL { ?i rdfs:label ?e FILTER(LANG(?e)="en") }
            OPTIONAL { ?i rdfs:label ?x FILTER(LANG(?x) IN ("mul","fr","de","it","es","nl")) }
            OPTIONAL { ?i p:P571/psv:P571 [ wikibase:timeValue ?t; wikibase:timePrecision ?pr ] }
            \(label("?i wdt:P170 ?xA", "A")) \(label("?i wdt:P186 ?xM", "M")) \(label("?i wdt:P135 ?xS", "S")) \(label("?i wdt:P195 ?xC", "C"))
            OPTIONAL { ?kw schema:about ?i; schema:isPartOf <https://ko.wikipedia.org/> } OPTIONAL { ?ew schema:about ?i; schema:isPartOf <https://en.wikipedia.org/> }
            } GROUP BY ?i
            """)
    }

    /// 그림에 무엇이 그려져 있는지
    public static func depictsURL(_ id: String) -> URL? {
        guard isID(id) else { return nil }
        return url("SELECT DISTINCT ?l WHERE { wd:\(id) wdt:P180 ?x . ?x rdfs:label ?l FILTER(LANG(?l) IN (\"ko\",\"en\")) } LIMIT 200")
    }

    public static func decodeDepicts(_ data: Data) throws -> [String] { try rows(data).compactMap { $0["l"] } }

    private static func url(_ query: String) -> URL? {
        var parts = URLComponents(string: "https://query.wikidata.org/sparql")
        parts?.queryItems = [URLQueryItem(name: "format", value: "json"), URLQueryItem(name: "query", value: query)]
        let escaped = parts?.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        parts?.percentEncodedQuery = escaped
        return parts?.url
    }

    private static func isID(_ text: String) -> Bool { text.first == "Q" && text.count > 1 && text.dropFirst().allSatisfy(\.isNumber) }

    private static func rows(_ data: Data) throws -> [[String: String]] {
        struct Response: Decodable {
            struct Results: Decodable { var bindings: [[String: Value]] }
            struct Value: Decodable { var value: String }
            var results: Results
        }
        return try JSONDecoder().decode(Response.self, from: data).results.bindings.map { $0.mapValues(\.value) }
    }

    private static func last(_ url: String?) -> String { url?.split(separator: "/").last.flatMap { String($0).removingPercentEncoding } ?? "" }

    public static func decodeCollection(_ data: Data) throws -> [CatalogEntry] {
        try rows(data).map { CatalogEntry(id: last($0["i"]), file: last($0["img"])) }.filter { isID($0.id) && !$0.file.isEmpty }
    }

    public static func decodeDetails(_ data: Data) throws -> [CatalogWork] {
        try rows(data).compactMap { row in
            func text(_ keys: String...) -> String { keys.lazy.compactMap { row[$0] }.first { !$0.isEmpty } ?? "" }
            let title = text("ko", "en", "any")
            guard !title.isEmpty else { return nil }
            let original = text("en", "any")
            let media = Set(text("medium").split(separator: "|").map(String.init))
            let medium = media == ["캔버스", "유채"] ? "캔버스에 유채" : media.sorted().joined(separator: ", ")
            let ko = last(row["kowiki"]), en = last(row["enwiki"])
            return CatalogWork(id: last(row["i"]), title: title, originalTitle: original == title ? "" : original, artist: text("artist", "artistEN"),
                               year: year(text("date"), precision: Int(text("precision")) ?? 0), medium: medium, movement: text("movement"),
                               collection: text("collection", "collectionEN"), language: !ko.isEmpty ? "ko" : !en.isEmpty ? "en" : "",
                               article: (ko.isEmpty ? en : ko).replacingOccurrences(of: "_", with: " "))
        }
    }

    /// "1866-01-01T00:00:00Z"를 정밀도에 맞춰 "1866년", "1500년대", "16세기"로
    static func year(_ date: String, precision: Int) -> String {
        let isBC = date.hasPrefix("-")
        guard let value = date.drop(while: { $0 == "-" || $0 == "+" }).split(separator: "-").first.flatMap({ Int($0) }), value > 0 else { return "" }
        let text: String
        switch precision {
        case 9...: text = "\(value)년"
        case 8: text = "\(value / 10 * 10)년대"
        case 7: text = "\((value - 1) / 100 + 1)세기"
        default: return ""
        }
        return isBC ? "기원전 " + text : text
    }

    /// 작은 그림 주소. hash는 파일 이름(빈칸은 밑줄)의 MD5입니다.
    public static func thumbnailURL(file: String, md5 hash: String) -> URL? {
        let name = file.replacingOccurrences(of: " ", with: "_")
        guard hash.count > 2, let escaped = name.addingPercentEncoding(withAllowedCharacters: .alphanumerics.union(CharacterSet(charactersIn: "-_.~"))) else { return nil }
        let lower = name.lowercased()
        let suffix = lower.hasSuffix(".tif") || lower.hasSuffix(".tiff") ? ".jpg" : lower.hasSuffix(".svg") ? ".png" : ""
        let prefix = suffix == ".jpg" ? "lossy-page1-" : ""
        return URL(string: "https://thumb.wikimedia.org/wikipedia/commons/thumb/\(hash.prefix(1))/\(hash.prefix(2))/\(escaped)/\(prefix)330px-\(escaped)\(suffix)")
    }
}

/// 가까운 순서로 줄 선 후보 가운데 자동으로 믿어도 되는 것을 고릅니다.
public func confidentMatch(_ distances: [Float], limit: Float, gap: Float) -> Bool {
    guard let first = distances.first, first < limit else { return false }
    return distances.count < 2 || distances[1] - first >= gap
}

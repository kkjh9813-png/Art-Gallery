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

public struct CatalogArtist: Codable, Hashable, Sendable {
    public var id: String
    public var names: [String]
    public init(id: String, names: [String]) { self.id = id; self.names = names }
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

    /// 원어 제목을 고르려고 받는 언어
    private static let languages = ["fr", "de", "it", "es", "nl", "ja", "zh", "no", "nb", "da", "sv", "ru", "pl", "pt", "cs", "hu", "fi", "en"]

    public static func detailURL(_ ids: [String]) -> URL? {
        let list = ids.filter(isID).map { "wd:\($0)" }.joined(separator: " ")
        guard !list.isEmpty else { return nil }
        func label(_ from: String, _ name: String) -> String {
            "OPTIONAL { \(from) . OPTIONAL { ?x\(name) rdfs:label ?k\(name) FILTER(LANG(?k\(name))=\"ko\") } OPTIONAL { ?x\(name) rdfs:label ?e\(name) FILTER(LANG(?e\(name)) IN (\"en\",\"mul\")) } }"
        }
        func gather(_ name: String, _ value: String, _ pattern: String) -> String { Self.gather(name, value, pattern, for: list) }
        let wanted = languages.map { "\"\($0)\"" }.joined(separator: ",")
        return url("""
            SELECT ?i (SAMPLE(?k) AS ?ko) (SAMPLE(?e) AS ?en) (SAMPLE(?x) AS ?any) (SAMPLE(?kA) AS ?artist) (SAMPLE(?eA) AS ?artistEN) (SAMPLE(?t) AS ?date) (SAMPLE(?pr) AS ?precision)
            (GROUP_CONCAT(DISTINCT ?kM; separator="|") AS ?medium) (SAMPLE(?kS) AS ?movement) (SAMPLE(?kC) AS ?collection) (SAMPLE(?eC) AS ?collectionEN) (SAMPLE(?kw) AS ?kowiki) (SAMPLE(?ew) AS ?enwiki)
            (SAMPLE(?p) AS ?img) (SAMPLE(?ka) AS ?koArtist) (SAMPLE(?ea) AS ?enArtist) (SAMPLE(?ls) AS ?labels) (SAMPLE(?ts) AS ?titles) (SAMPLE(?ns) AS ?native) (SAMPLE(?ss) AS ?spoken)
            (SAMPLE(?al) AS ?artistLabels) (SAMPLE(?av) AS ?artistNames) (SAMPLE(?cn) AS ?creators) WHERE {
            VALUES ?i { \(list) }
            OPTIONAL { ?i rdfs:label ?k FILTER(LANG(?k)="ko") } OPTIONAL { ?i rdfs:label ?e FILTER(LANG(?e)="en") }
            OPTIONAL { ?i rdfs:label ?x FILTER(LANG(?x) IN ("mul","fr","de","it","es","nl")) }
            OPTIONAL { ?i wdt:P18 ?p }
            OPTIONAL { ?i p:P571/psv:P571 [ wikibase:timeValue ?t; wikibase:timePrecision ?pr ] }
            \(label("?i wdt:P170 ?xA", "A")) \(label("?i wdt:P186 ?xM", "M")) \(label("?i wdt:P135 ?xS", "S")) \(label("?i wdt:P195 ?xC", "C"))
            OPTIONAL { ?kw schema:about ?i; schema:isPartOf <https://ko.wikipedia.org/> } OPTIONAL { ?ew schema:about ?i; schema:isPartOf <https://en.wikipedia.org/> }
            OPTIONAL { ?i wdt:P170 ?ya . ?ka schema:about ?ya; schema:isPartOf <https://ko.wikipedia.org/> } OPTIONAL { ?i wdt:P170 ?za . ?ea schema:about ?za; schema:isPartOf <https://en.wikipedia.org/> }
            \(gather("ls", "CONCAT(LANG(?l1),\":\",?l1)", "?i rdfs:label ?l1 FILTER(LANG(?l1) IN (\(wanted)))"))
            \(gather("ts", "CONCAT(LANG(?t1),\":\",?t1)", "?i wdt:P1476 ?t1"))
            \(gather("ns", "?n1", "?i wdt:P170/wdt:P103/wdt:P218 ?n1"))
            \(gather("ss", "?s1", "?i wdt:P170/wdt:P1412/wdt:P218 ?s1"))
            \(gather("al", "CONCAT(LANG(?l2),\":\",?l2)", "?i wdt:P170/rdfs:label ?l2 FILTER(LANG(?l2) IN (\(wanted)))"))
            \(gather("av", "CONCAT(LANG(?v1),\":\",?v1)", "?i wdt:P170/wdt:P1559 ?v1"))
            \(gather("cn", "STR(?c1)", "?i wdt:P170 ?c1"))
            } GROUP BY ?i
            """)
    }

    /// 여러 값이 서로 곱해져 느려지지 않도록 이름과 언어는 따로 모읍니다.
    private static func gather(_ name: String, _ value: String, _ pattern: String, for list: String) -> String {
        "OPTIONAL { SELECT ?i (GROUP_CONCAT(DISTINCT \(value); separator=\"\\n\") AS ?\(name)) WHERE { VALUES ?i { \(list) } \(pattern) } GROUP BY ?i }"
    }

    /// 작가가 쓰던 언어의 제목(작가 이름에도 씁니다). 모르면 빈칸
    static func originalTitle(labels: String, titles: String, native: String, spoken: String) -> String {
        func pairs(_ text: String) -> [(code: String, text: String)] {
            text.split(separator: "\n").compactMap { line in
                let parts = line.split(separator: ":", maxSplits: 1).map(String.init)
                return parts.count == 2 ? (parts[0], parts[1]) : nil
            }
        }
        let labels = pairs(labels), titles = pairs(titles)
        var codes = (native.isEmpty ? spoken : native).split(separator: "\n").map(String.init).sorted()
        if codes.count > 1 { codes.removeAll { $0 == "en" } } // 영어는 나중에 배운 말일 때가 많습니다.
        // 두 언어를 쓴 작가라면 작품에 붙은 정식 제목의 언어를 따릅니다.
        if codes.count > 1, let title = titles.first(where: { codes.contains($0.code) }) { return labels.first { $0.code == title.code }?.text ?? title.text }
        for code in codes { if let found = labels.first(where: { $0.code == code }) ?? titles.first(where: { $0.code == code }) { return found.text } }
        return ""
    }

    // MARK: 전시회와 작가

    /// 이 미술관 소장품의 작가들(번호, 한국어, 영어 이름)
    public static func artistsURL(near point: Coordinate) -> URL? {
        url("""
            SELECT ?a (SAMPLE(?k) AS ?ko) (SAMPLE(?e) AS ?en) (COUNT(DISTINCT ?i) AS ?n) WHERE {
            \(around(point)) ?i wdt:P195 ?m; wdt:P18 ?p; wdt:P170 ?a . ?a wdt:P31 wd:Q5 .
            OPTIONAL { ?a rdfs:label ?k FILTER(LANG(?k)="ko") } OPTIONAL { ?a rdfs:label ?e FILTER(LANG(?e) IN ("en","mul")) }
            } GROUP BY ?a ORDER BY DESC(?n) LIMIT 600
            """)
    }

    public static func decodeArtists(_ data: Data) throws -> [CatalogArtist] {
        try rows(data).map { row in CatalogArtist(id: last(row["a"]), names: [row["ko"], row["en"]].compactMap { $0 }.filter { !$0.isEmpty }) }.filter { isID($0.id) && !$0.names.isEmpty }
    }

    /// 작가들의 한국어·원어·영어 이름
    public static func artistNamesURL(_ ids: [String]) -> URL? {
        let list = ids.filter(isID).map { "wd:\($0)" }.joined(separator: " ")
        guard !list.isEmpty else { return nil }
        let wanted = (languages + ["ko", "mul"]).map { "\"\($0)\"" }.joined(separator: ",")
        return url("""
            SELECT ?i (SAMPLE(?al) AS ?labels) (SAMPLE(?av) AS ?names) (SAMPLE(?ns) AS ?native) (SAMPLE(?ss) AS ?spoken) WHERE { VALUES ?i { \(list) }
            \(gather("al", "CONCAT(LANG(?l2),\":\",?l2)", "?i rdfs:label ?l2 FILTER(LANG(?l2) IN (\(wanted)))", for: list))
            \(gather("av", "CONCAT(LANG(?v1),\":\",?v1)", "?i wdt:P1559 ?v1", for: list))
            \(gather("ns", "?n1", "?i wdt:P103/wdt:P218 ?n1", for: list))
            \(gather("ss", "?s1", "?i wdt:P1412/wdt:P218 ?s1", for: list))
            } GROUP BY ?i
            """)
    }

    public static func decodeArtistNames(_ data: Data) throws -> [CatalogArtist] {
        try rows(data).compactMap { row in
            let labels = row["labels"] ?? ""
            func label(_ code: String) -> String { labels.split(separator: "\n").first { $0.hasPrefix(code + ":") }.map { String($0.dropFirst(code.count + 1)) } ?? "" }
            let native = originalTitle(labels: labels, titles: row["names"] ?? "", native: row["native"] ?? "", spoken: row["spoken"] ?? "")
            let names = [label("ko"), native, label("mul"), label("en")].filter { !$0.isEmpty }
            return names.isEmpty ? nil : CatalogArtist(id: last(row["i"]), names: names)
        }
    }

    /// 특별전 작가의 작품. 다른 미술관에서 빌려 온 작품도 알아보려고 소장처를 가리지 않습니다.
    public static func worksURL(by artists: [String], limit: Int) -> URL? {
        let list = artists.filter(isID).map { "wd:\($0)" }.joined(separator: " ")
        guard !list.isEmpty else { return nil }
        return url("""
            SELECT ?i (SAMPLE(?p) AS ?img) (MAX(?k) AS ?n) WHERE { VALUES ?a { \(list) }
            ?i wdt:P170 ?a; wdt:P18 ?p; wikibase:sitelinks ?k . } GROUP BY ?i ORDER BY DESC(?n) LIMIT \(limit)
            """)
    }

    /// 이 작품들이 이 전시회들에 나왔는지. 언제 갔는지는 보내지 않습니다.
    public static func shownURL(_ works: [String], in shows: [String]) -> URL? {
        func list(_ ids: [String]) -> String { ids.filter(isID).map { "wd:\($0)" }.joined(separator: " ") }
        guard !list(works).isEmpty, !list(shows).isEmpty else { return nil }
        return url("SELECT DISTINCT ?i ?x WHERE { VALUES ?i { \(list(works)) } VALUES ?x { \(list(shows)) } ?i wdt:P608 ?x . }")
    }

    /// 작품 번호 → 전시회 번호들
    public static func decodeShown(_ data: Data) throws -> [String: Set<String>] {
        try rows(data).reduce(into: [:]) { $0[last($1["i"]), default: []].insert(last($1["x"])) }
    }

    /// 제목이나 작가 이름으로 작품 찾기. 사용자가 적은 말만 보냅니다.
    public static func searchURL(_ text: String, limit: Int = 12) -> URL? {
        let words = text.map { $0.isLetter || $0.isNumber || "'’-.".contains($0) ? $0 : " " }.reduce(into: "") { $0.append($1) }.split(separator: " ").prefix(12).joined(separator: " ")
        guard !words.isEmpty else { return nil }
        return url("""
            SELECT ?i (SAMPLE(?p) AS ?img) (MIN(?o) AS ?n) WHERE {
            SERVICE wikibase:mwapi { bd:serviceParam wikibase:endpoint "www.wikidata.org"; wikibase:api "Search"; wikibase:limit 50; mwapi:srsearch "\(words) haswbstatement:P170 haswbstatement:P18"; mwapi:srlimit "50".
            ?i wikibase:apiOutputItem mwapi:title . ?o wikibase:apiOrdinal true . }
            ?i wdt:P18 ?p . } GROUP BY ?i ORDER BY ?n LIMIT \(limit)
            """)
    }

    private static func around(_ point: Coordinate) -> String {
        // 100m쯤으로 뭉뚱그려 보냅니다.
        let place = String(format: "Point(%.3f %.3f)", locale: Locale(identifier: "en_US_POSIX"), point.longitude, point.latitude)
        return "SERVICE wikibase:around { ?m wdt:P625 ?l . bd:serviceParam wikibase:center \"\(place)\"^^geo:wktLiteral ; wikibase:radius \"0.35\" . }"
    }

    /// 그림에 무엇이 그려져 있는지
    public static func depictsURL(_ id: String) -> URL? {
        guard isID(id) else { return nil }
        return url("SELECT DISTINCT ?l WHERE { wd:\(id) wdt:P180 ?x . ?x rdfs:label ?l FILTER(LANG(?l) IN (\"ko\",\"en\")) } LIMIT 200")
    }

    public static func decodeDepicts(_ data: Data) throws -> [String] { try rows(data).compactMap { $0["l"] } }

    /// 이 미술관에서 그날(YYYY-MM-DD) 열리던 전시회. 여러 곳을 도는 전시는 이 미술관의 기간이 적힌 것만 씁니다.
    public static func exhibitionsURL(near point: Coordinate, day: String) -> URL? {
        guard ExhibitionListing.date(day) != nil else { return nil }
        let place = String(format: "Point(%.3f %.3f)", locale: Locale(identifier: "en_US_POSIX"), point.longitude, point.latitude)
        return url("""
            SELECT ?i (SAMPLE(?k) AS ?ko) (SAMPLE(?e) AS ?en) (SAMPLE(?x) AS ?any) (MIN(?s) AS ?start) (MAX(?f) AS ?end) WHERE {
            SERVICE wikibase:around { ?m wdt:P625 ?l . bd:serviceParam wikibase:center "\(place)"^^geo:wktLiteral ; wikibase:radius "0.35" . }
            ?i p:P276 ?at . ?at ps:P276 ?m . ?i wdt:P31/wdt:P279* wd:Q464980 .
            OPTIONAL { ?at pq:P580 ?s1 ; pq:P582 ?f1 }
            OPTIONAL { ?i wdt:P580 ?s2 ; wdt:P582 ?f2 . FILTER NOT EXISTS { ?i wdt:P276 ?a1, ?a2 . FILTER(?a1 != ?a2) } }
            BIND(COALESCE(?s1, ?s2) AS ?s) BIND(COALESCE(?f1, ?f2) AS ?f)
            FILTER(?s <= "\(day)T23:59:59Z"^^xsd:dateTime && ?f >= "\(day)T00:00:00Z"^^xsd:dateTime)
            OPTIONAL { ?i rdfs:label ?k FILTER(LANG(?k)="ko") } OPTIONAL { ?i rdfs:label ?e FILTER(LANG(?e)="en") } OPTIONAL { ?i rdfs:label ?x FILTER(LANG(?x) IN ("mul","fr","de","it","es","nl")) }
            } GROUP BY ?i LIMIT 50
            """)
    }

    public static func decodeExhibitions(_ data: Data, at museum: Museum) throws -> [FoundExhibition] {
        try rows(data).compactMap { row in
            guard let title = [row["ko"], row["en"], row["any"]].lazy.compactMap({ $0 }).first(where: { !$0.isEmpty }),
                  let start = ExhibitionListing.date(row["start"] ?? ""), let end = ExhibitionListing.date(row["end"] ?? ""), start <= end else { return nil }
            var show = FoundExhibition(title: title, start: start, end: end, place: museum.name, coordinate: museum.coordinate)
            show.id = last(row["i"])
            return show
        }
    }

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
            let english = text("en", "any")
            let native = originalTitle(labels: text("labels"), titles: text("titles"), native: text("native"), spoken: text("spoken"))
            let original = native.isEmpty ? english : native
            let title = row["ko"].flatMap { $0.isEmpty ? nil : $0 } ?? original
            guard !title.isEmpty else { return nil }
            let media = Set(text("medium").split(separator: "|").map(String.init))
            let medium = media == ["캔버스", "유채"] ? "캔버스에 유채" : media.sorted().joined(separator: ", ")
            let ko = last(row["kowiki"]), en = last(row["enwiki"])
            let koArtist = last(row["koArtist"]), enArtist = last(row["enArtist"])
            var work = CatalogWork(id: last(row["i"]), title: title, originalTitle: original == title ? "" : original, artist: text("artist", "artistEN"),
                               year: year(text("date"), precision: Int(text("precision")) ?? 0), medium: medium, movement: text("movement"),
                               collection: text("collection", "collectionEN"), language: !ko.isEmpty ? "ko" : !en.isEmpty ? "en" : "",
                               article: (ko.isEmpty ? en : ko).replacingOccurrences(of: "_", with: " "))
            if text("creators").split(separator: "\n").count < 2 { // 여럿이면 서로 다른 사람의 이름이 짝지어질 수 있어 비워 둡니다.
                work.artistOriginal = text("artistEN")
                work.artistNative = originalTitle(labels: text("artistLabels"), titles: text("artistNames"), native: text("native"), spoken: text("spoken"))
            }
            work.englishTitle = english
            work.image = last(row["img"])
            work.artistLanguage = !koArtist.isEmpty ? "ko" : !enArtist.isEmpty ? "en" : ""
            work.artistArticle = (koArtist.isEmpty ? enArtist : koArtist).replacingOccurrences(of: "_", with: " ")
            return work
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
    public static func thumbnailURL(file: String, md5 hash: String, width: Int = 330) -> URL? {
        let name = file.replacingOccurrences(of: " ", with: "_")
        guard hash.count > 2, let escaped = name.addingPercentEncoding(withAllowedCharacters: .alphanumerics.union(CharacterSet(charactersIn: "-_.~"))) else { return nil }
        let lower = name.lowercased()
        let suffix = lower.hasSuffix(".tif") || lower.hasSuffix(".tiff") ? ".jpg" : lower.hasSuffix(".svg") ? ".png" : ""
        let prefix = suffix == ".jpg" ? "lossy-page1-" : ""
        return URL(string: "https://thumb.wikimedia.org/wikipedia/commons/thumb/\(hash.prefix(1))/\(hash.prefix(2))/\(escaped)/\(prefix)\(width)px-\(escaped)\(suffix)")
    }
}

/// 가까운 순서로 줄 선 후보 가운데 자동으로 믿어도 되는 것을 고릅니다.
public func confidentMatch(_ distances: [Float], limit: Float, gap: Float) -> Bool {
    guard let first = distances.first, first < limit else { return false }
    return distances.count < 2 || distances[1] - first >= gap
}

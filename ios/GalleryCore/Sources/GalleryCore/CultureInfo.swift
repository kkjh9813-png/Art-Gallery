// 한국 전시회: 한국문화정보원 "한눈에보는문화정보조회서비스"(공공데이터포털). 사용자 본인의 무료 인증키를 씁니다.
// 설명서: https://www.culture.go.kr/industry/apiGuideA.do
import Foundation
#if canImport(FoundationXML)
import FoundationXML
#endif

public enum CultureInfo {
    public enum Failure: Error, Equatable { case badKey, tooMany, unreadable, service(String) }
    public enum Area: Sendable {
        /// 이 좌표를 둘러싼 500m쯤
        case around(Coordinate)
        case place(String)
        case everywhere
    }
    public static let pageSize = 100

    /// 전시(D000) 목록 주소. 보내는 것은 미술관 위치나 이름, 날짜, 인증키뿐입니다.
    public static func listURL(_ area: Area, from: Date, to: Date, page: Int, key: String) -> URL? {
        let key = cleanKey(key)
        guard !key.isEmpty else { return nil }
        func day(_ date: Date) -> String { dayKey(date, timeZoneID: "Asia/Seoul").filter(\.isNumber) }
        var items = [("realmCode", "D000"), ("from", day(from)), ("to", day(to)), ("PageNo", "\(page)"), ("numOfrows", "\(pageSize)"), ("sortStdr", "1")]
        switch area {
        case .around(let point):
            func text(_ value: Double) -> String { String(format: "%.4f", locale: Locale(identifier: "en_US_POSIX"), value) }
            items += [("gpsxfrom", text(point.longitude - 0.006)), ("gpsxto", text(point.longitude + 0.006)),
                      ("gpsyfrom", text(point.latitude - 0.005)), ("gpsyto", text(point.latitude + 0.005))]
        case .place(let name): items.append(("place", name))
        case .everywhere: break
        }
        items.append(("serviceKey", key))
        let safe = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")
        let query = items.map { "\($0.0)=\($0.1.addingPercentEncoding(withAllowedCharacters: safe) ?? "")" }.joined(separator: "&")
        return URL(string: "https://apis.data.go.kr/B553457/cultureinfo/realm2?" + query)
    }

    /// 포털은 같은 키를 두 가지(Encoding·Decoding)로 보여 줍니다. 어느 쪽을 넣어도 되게 합니다.
    public static func cleanKey(_ text: String) -> String {
        let key = text.filter { !$0.isWhitespace }
        return key.contains("%") ? key.removingPercentEncoding ?? key : key
    }

    public static func decode(_ data: Data) throws -> (shows: [FoundExhibition], count: Int) {
        let reader = Reader()
        let parser = XMLParser(data: data)
        parser.delegate = reader
        guard parser.parse() else { throw Failure.unreadable }
        let code = reader.header["returnReasonCode"] ?? reader.header["resultCode"] ?? ""
        switch Int(code) {
        case 0?, 3?: break // 3: 자료 없음
        case 20?, 30?, 31?, 32?: throw Failure.badKey
        case 22?: throw Failure.tooMany
        case .some: throw Failure.service(reader.header["returnAuthMsg"] ?? reader.header["resultMsg"] ?? code)
        case nil: if reader.items.isEmpty && reader.header["totalCount"] == nil { throw Failure.unreadable }
        }
        let shows = reader.items.compactMap { item -> FoundExhibition? in
            let title = plain(item["title"] ?? "")
            guard !title.isEmpty, item["realmName"].map({ $0.isEmpty || $0.contains("전시") }) ?? true,
                  let start = ExhibitionListing.date(item["startDate"] ?? ""), let end = ExhibitionListing.date(item["endDate"] ?? ""), start <= end else { return nil }
            var point: Coordinate?
            if let x = Double(item["gpsX"] ?? ""), let y = Double(item["gpsY"] ?? ""), (124...132).contains(x), (33...39).contains(y) { point = Coordinate(latitude: y, longitude: x) }
            return FoundExhibition(title: title, start: start, end: end, place: plain(item["place"] ?? ""), coordinate: point)
        }
        return (shows, reader.items.count)
    }

    /// 제목에 &lt; 같은 기호가 한 번 더 바뀌어 들어온 것을 되돌립니다.
    private static func plain(_ text: String) -> String {
        [("&lt;", "<"), ("&gt;", ">"), ("&quot;", "\""), ("&#39;", "'"), ("&apos;", "'"), ("&nbsp;", " "), ("&amp;", "&")]
            .reduce(text) { $0.replacingOccurrences(of: $1.0, with: $1.1) }.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private final class Reader: NSObject, XMLParserDelegate {
        var header: [String: String] = [:]
        var items: [[String: String]] = []
        private var item: [String: String]?
        private var text = ""

        func parser(_ parser: XMLParser, didStartElement name: String, namespaceURI: String?, qualifiedName: String?, attributes: [String: String] = [:]) {
            text = ""
            if name == "item" { item = [:] }
        }
        func parser(_ parser: XMLParser, foundCharacters string: String) { text += string }
        func parser(_ parser: XMLParser, foundCDATA block: Data) { text += String(decoding: block, as: UTF8.self) }
        func parser(_ parser: XMLParser, didEndElement name: String, namespaceURI: String?, qualifiedName: String?) {
            let value = text.trimmingCharacters(in: .whitespacesAndNewlines)
            text = ""
            if name == "item" { if let item { items.append(item) }; item = nil }
            else if item != nil { item?[name] = value }
            else if !value.isEmpty { header[name] = value }
        }
    }
}

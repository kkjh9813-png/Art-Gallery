// 받아 둔 작품 목록과 그림 특징을 임시 폴더에 보관합니다. 지워져도 다시 받으면 됩니다.
import Foundation
import GalleryCore

struct CatalogStore: Sendable {
    static let standardFolder = URL.cachesDirectory.appending(path: "ArtworkCatalog")
    let folder: URL

    // MARK: 미술관별 작품 목록

    /// 이름을 붙여 둔 목록(소장품, 작가, 작품 정보)
    func load<Value: Decodable>(_ name: String) -> Value? {
        (try? Data(contentsOf: folder.appending(path: name + ".json"))).flatMap { try? JSONDecoder().decode(Value.self, from: $0) }
    }

    func save(_ value: some Encodable, as name: String) {
        makeFolder()
        try? JSONEncoder().encode(value).write(to: folder.appending(path: name + ".json"), options: .atomic)
    }

    static func name(_ kind: String, _ point: Coordinate) -> String {
        String(format: "%@_%.3f_%.3f", locale: Locale(identifier: "en_US_POSIX"), kind, point.latitude, point.longitude)
    }

    // MARK: 그림 특징

    // 작품 번호 → [전체, 조각, 조각 …]. 파일 이름의 숫자는 조각을 나누는 방법이 바뀔 때 올립니다.
    private var workFile: URL { folder.appending(path: "works2.plist") }

    func works() -> [String: ArtworkMatcher.Work] {
        let saved = (try? Data(contentsOf: workFile)).flatMap { try? PropertyListDecoder().decode([String: [Data]].self, from: $0) } ?? [:]
        return saved.compactMapValues { rows in
            let vectors = rows.map { row in row.map { Int8(bitPattern: $0) } }
            return vectors.first.map { ArtworkMatcher.Work(whole: $0, parts: Array(vectors.dropFirst())) }
        }
    }

    func save(_ works: [String: ArtworkMatcher.Work]) {
        makeFolder()
        let encoder = PropertyListEncoder()
        encoder.outputFormat = .binary
        try? encoder.encode(works.mapValues { ([$0.whole] + $0.parts).map { row in Data(row.map { UInt8(bitPattern: $0) }) } }).write(to: workFile, options: .atomic)
        for old in ["vectors.plist", "works.plist"] { try? FileManager.default.removeItem(at: folder.appending(path: old)) } // 조각이 적던 예전 자료
    }

    func size() -> Int64 {
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.fileSizeKey])) ?? []
        return files.reduce(0) { $0 + Int64((try? $1.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0) }
    }

    func clear() { try? FileManager.default.removeItem(at: folder) }

    /// 파일 이름에 미술관 위치가 들어가므로 잠긴 동안 열 수 없게 만듭니다. 안에 새로 만드는 파일도 폴더를 따릅니다.
    private func makeFolder() { try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true, attributes: [.protectionKey: DataProtection.level]) }
}

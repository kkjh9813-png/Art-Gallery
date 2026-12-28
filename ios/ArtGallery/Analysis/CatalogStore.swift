// 받아 둔 작품 목록과 그림 특징을 임시 폴더에 보관합니다. 지워져도 다시 받으면 됩니다.
import Foundation
import GalleryCore

struct CatalogStore: Sendable {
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

    // 작품 번호 → [전체, 조각, 조각 …]. 숫자 하나를 1바이트로 줄여 둡니다(비교 결과는 거의 같습니다).
    private var workFile: URL { folder.appending(path: "works.plist") }
    private static let scale: Float = 400

    func works() -> [String: ArtworkMatcher.Work] {
        let saved = (try? Data(contentsOf: workFile)).flatMap { try? PropertyListDecoder().decode([String: [Data]].self, from: $0) } ?? [:]
        return saved.compactMapValues { rows in
            let vectors = rows.map { row in row.map { Float(Int8(bitPattern: $0)) / Self.scale } }
            return vectors.first.map { ArtworkMatcher.Work(whole: $0, parts: Array(vectors.dropFirst())) }
        }
    }

    func save(_ works: [String: ArtworkMatcher.Work]) {
        makeFolder()
        let encoder = PropertyListEncoder()
        encoder.outputFormat = .binary
        func pack(_ vector: ArtworkMatcher.Vector) -> Data { Data(vector.map { UInt8(bitPattern: Int8(max(-127, min(127, ($0 * Self.scale).rounded())))) }) }
        try? encoder.encode(works.mapValues { ([$0.whole] + $0.parts).map(pack) }).write(to: workFile, options: .atomic)
        try? FileManager.default.removeItem(at: folder.appending(path: "vectors.plist")) // 조각이 없던 예전 자료
    }

    func size() -> Int64 {
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.fileSizeKey])) ?? []
        return files.reduce(0) { $0 + Int64((try? $1.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0) }
    }

    func clear() { try? FileManager.default.removeItem(at: folder) }

    private func makeFolder() { try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true) }
}

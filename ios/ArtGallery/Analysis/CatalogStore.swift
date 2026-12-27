// 받아 둔 작품 목록과 그림 특징을 임시 폴더에 보관합니다. 지워져도 다시 받으면 됩니다.
import Foundation
import GalleryCore

struct CatalogStore: Sendable {
    let folder: URL

    // MARK: 미술관별 작품 목록

    func collection(near point: Coordinate) -> [CatalogEntry]? {
        (try? Data(contentsOf: file(point))).flatMap { try? JSONDecoder().decode([CatalogEntry].self, from: $0) }
    }

    func save(_ entries: [CatalogEntry], near point: Coordinate) {
        makeFolder()
        try? JSONEncoder().encode(entries).write(to: file(point))
    }

    private func file(_ point: Coordinate) -> URL {
        folder.appending(path: String(format: "museum_%.3f_%.3f.json", locale: Locale(identifier: "en_US_POSIX"), point.latitude, point.longitude))
    }

    // MARK: 그림 특징

    private var vectorFile: URL { folder.appending(path: "vectors.plist") }

    func vectors() -> [String: ArtworkMatcher.Vector] {
        let saved = (try? Data(contentsOf: vectorFile)).flatMap { try? PropertyListDecoder().decode([String: Data].self, from: $0) } ?? [:]
        return saved.mapValues { data in data.withUnsafeBytes { Array($0.bindMemory(to: Float.self)) } }
    }

    func save(_ vectors: [String: ArtworkMatcher.Vector]) {
        makeFolder()
        let encoder = PropertyListEncoder()
        encoder.outputFormat = .binary
        try? encoder.encode(vectors.mapValues { vector in vector.withUnsafeBufferPointer { Data(buffer: $0) } }).write(to: vectorFile, options: .atomic)
    }

    func size() -> Int64 {
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.fileSizeKey])) ?? []
        return files.reduce(0) { $0 + Int64((try? $1.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0) }
    }

    func clear() { try? FileManager.default.removeItem(at: folder) }

    private func makeFolder() { try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true) }
}

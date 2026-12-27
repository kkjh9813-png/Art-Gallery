// 어떤 작품인지 찾기: 미술관 소장품과 널리 알려진 그림의 작은 이미지를 내려받아 두고, 내 사진과 아이폰 안에서 비교합니다.
// 내 사진은 밖으로 나가지 않습니다. 밖으로 보내는 것은 앱에 든 미술관의 위치와 작품 번호·제목뿐입니다.
import CryptoKit
import Foundation
import GalleryCore
import UIKit

actor ArtworkCatalog {
    static let shared = ArtworkCatalog()

    struct Found: Sendable {
        /// 확실할 때만 채웁니다.
        var best: CatalogWork?
        var candidates: [CatalogWork] = []
    }

    typealias Fetch = @Sendable (URL) async throws -> Data

    // tools/artindex/evaluate.swift 로 잰 값(전시장처럼 꾸민 사진 347장): 자동으로 채운 77% 가운데 틀린 것 0%,
    // 목록에 없는 작품을 잘못 채운 것 2.6%. 확인 화면 없이 채울 때는 더 엄격하게 봅니다(0.3%).
    static let limit: Float = 0.7      // 이보다 멀면 자동으로 채우지 않음
    static let strictLimit: Float = 0.6
    static let gap: Float = 0.1        // 두 번째 후보와 이만큼은 벌어져야 믿음
    static let looseLimit: Float = 0.85// 후보로 보여 줄 최대 거리

    /// 그림을 받는 데 쓰는 최대 시간. 다 못 받으면 받은 것까지만 비교하고, 나머지는 다음에 이어서 받습니다.
    static let maxSeconds: TimeInterval = 180

    private let store: CatalogStore
    private let fetch: Fetch
    private let describe: ArtworkMatcher.Describe
    private let famous: [CatalogEntry]
    private var vectors: [String: ArtworkMatcher.Vector]?
    private var details: [String: CatalogWork] = [:]
    private var clearCount = 0

    init(folder: URL = URL.cachesDirectory.appending(path: "ArtworkCatalog"), famous: [CatalogEntry]? = nil, fetch: @escaping Fetch = { try await WebClient.get($0) },
         describe: @escaping ArtworkMatcher.Describe = { try ArtworkMatcher.vector(of: $0) }) {
        store = CatalogStore(folder: folder)
        self.fetch = fetch
        self.describe = describe
        self.famous = famous ?? Bundle.main.url(forResource: "FamousWorks", withExtension: "json")
            .flatMap { try? JSONDecoder().decode([CatalogEntry].self, from: Data(contentsOf: $0)) } ?? []
    }

    static var isOn: Bool { UserDefaults.standard.object(forKey: SettingKey.lookUp) as? Bool ?? true }

    /// 받아 둔 목록과 그림 특징을 모두 지웁니다. 받는 중이던 것도 저장하지 않습니다.
    func clear() {
        clearCount += 1
        vectors = nil
        details = [:]
        store.clear()
    }

    /// 받아 둔 자료의 크기
    func size() -> Int64 { store.size() }

    /// 소장품을 물어봐도 되는 곳. 앱에 든 공개 미술관만이며, 직접 등록한 장소(작업실 등)는 해당하지 않습니다.
    static func publicMuseum(near point: Coordinate?) -> Museum? { point.flatMap { nearestMuseum(to: $0, in: MuseumDirectory.all) } }

    // MARK: 비교할 그림 준비

    /// 미술관 소장품 목록과 작은 그림을 준비합니다. 한 번 받은 것은 다시 받지 않습니다.
    func prepare(near point: Coordinate?, progress: @MainActor @Sendable (Int, Int) -> Void = { _, _ in }) async {
        guard Self.isOn else { return }
        let started = clearCount
        var wanted = await collection(near: Self.publicMuseum(near: point)?.coordinate)
        guard started == clearCount else { return }
        // 소장품 자료가 적은 곳(기획전 위주의 전시장 등)은 널리 알려진 그림과도 비교합니다.
        if wanted.count < 100 { wanted += famous }
        if vectors == nil { vectors = store.vectors() }
        var seen = Set(vectors?.keys.map { $0 } ?? [])
        let missing = wanted.filter { seen.insert($0.id).inserted }
        guard !missing.isEmpty else { return }

        await progress(0, missing.count)
        let deadline = Date.now.addingTimeInterval(Self.maxSeconds)
        var done = 0, failures = 0, isStopped = false, next = missing.startIndex
        await withTaskGroup(of: (String, ArtworkMatcher.Vector?).self) { group in
            func add() {
                guard next < missing.endIndex, failures < 12, !isStopped else { return } // 인터넷이 끊겼거나 제한에 걸리면 그만둡니다.
                let entry = missing[next], fetch = fetch, describe = describe
                next += 1
                group.addTask { (entry.id, await Self.vector(of: entry, fetch: fetch, describe: describe)) }
            }
            for _ in 0..<4 { add() }
            for await (id, vector) in group {
                done += 1
                if started != clearCount { isStopped = true }
                if let vector, !isStopped { vectors?[id] = vector; failures = 0 } else { failures += 1 }
                await progress(done, missing.count)
                if Task.isCancelled || Date.now > deadline { isStopped = true }
                add()
            }
        }
        if started == clearCount { store.save(vectors ?? [:]) }
    }

    private static func vector(of entry: CatalogEntry, fetch: Fetch, describe: @escaping ArtworkMatcher.Describe) async -> ArtworkMatcher.Vector? {
        let hash = Insecure.MD5.hash(data: Data(entry.file.replacingOccurrences(of: " ", with: "_").utf8)).map { String(format: "%02x", $0) }.joined()
        guard let url = Wikidata.thumbnailURL(file: entry.file, md5: hash), let data = try? await fetch(url), let image = UIImage(data: data)?.cgImage else { return nil }
        return try? await VisionQueue.run { try describe(image) }
    }

    private func collection(near point: Coordinate?) async -> [CatalogEntry] {
        guard let point, let url = Wikidata.collectionURL(near: point, limit: 500) else { return [] }
        if let saved = store.collection(near: point) { return saved }
        let started = clearCount
        guard let data = try? await fetch(url), started == clearCount, let entries = try? Wikidata.decodeCollection(data) else { return [] }
        store.save(entries, near: point)
        return entries
    }

    // MARK: 찾기

    func identify(_ preview: Data, strict: Bool = false) async -> Found {
        guard Self.isOn else { return Found() }
        if vectors == nil { vectors = store.vectors() }
        guard let vectors, !vectors.isEmpty, let image = UIImage(data: preview)?.cgImage else { return Found() }
        let describe = describe
        guard let queries = try? await VisionQueue.run({ ArtworkMatcher.queryVectors(of: image, describe: describe) }) else { return Found() }
        let near = vectors.map { (id: $0.key, distance: ArtworkMatcher.distance(queries, to: $0.value)) }.sorted { $0.distance < $1.distance }.prefix(4)
            .filter { $0.distance < Self.looseLimit }
        guard !near.isEmpty else { return Found() }
        let works = await works(near.map(\.id))
        let isSure = confidentMatch(near.map(\.distance), limit: strict ? Self.strictLimit : Self.limit, gap: Self.gap)
        return Found(best: isSure ? works.first { $0.id == near[0].id } : nil, candidates: works)
    }

    /// 그림에 그려진 것들의 이름
    func depicted(in id: String) async -> [String] {
        guard Self.isOn, let url = Wikidata.depictsURL(id), let data = try? await fetch(url) else { return [] }
        return (try? Wikidata.decodeDepicts(data)) ?? []
    }

    /// 번호로 제목·작가·연도 등을 가져옵니다(주어진 순서대로).
    func works(_ ids: [String]) async -> [CatalogWork] {
        let missing = ids.filter { details[$0] == nil }
        if let url = Wikidata.detailURL(missing), let data = try? await fetch(url), let works = try? Wikidata.decodeDetails(data) {
            for work in works { details[work.id] = work }
        }
        return ids.compactMap { details[$0] }
    }
}

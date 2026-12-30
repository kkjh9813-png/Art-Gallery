// 어떤 작품인지 찾기: 미술관 소장품과 널리 알려진 그림의 작은 이미지를 내려받아 두고, 내 사진과 아이폰 안에서 비교합니다.
// 내 사진은 밖으로 나가지 않습니다. 밖으로 보내는 것은 앱에 든 미술관의 위치, 작품·작가·전시회 번호, 직접 적은 검색어뿐입니다.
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
        /// 비슷한 그림은 있는데 제목 등을 받지 못했을 때
        var isMissingDetails = false
    }

    /// 그림끼리 비교한 결과 하나
    struct Near: Sendable {
        var id: String
        var distance: Float
        var isPart: Bool
        /// 많이 닮지는 않았지만 참고로 보여 줄 것인지
        var isDistant = false
        /// 가운데를 좁혀 보고 더한 후보인지. 자동으로 정하는 데는 쓰지 않습니다.
        var isExtra = false
    }

    typealias Fetch = @Sendable (URL) async throws -> Data

    // tools/artindex/evaluate.swift 로 잰 값(전시장처럼 꾸민 사진 347장): 자동으로 채운 77% 가운데 틀린 것 0%,
    // 목록에 없는 작품을 잘못 채운 것 2.6%. 확인 화면 없이 채울 때는 더 엄격하게 봅니다(0.3%).
    // 그림의 일부만 찍은 사진(evaluate_part.swift, 200장): 가로세로 절반을 찍으면 정답이 첫 번째 87%, 넷 안에 96%.
    // 35%면 68%·83%, 4분의 1이면 51%·70%로 떨어집니다. 자동으로 잘못 채우는 것은 절반일 때 0.5%, 4분의 1일 때 1.5%.
    static let limit: Float = 0.7      // 이보다 멀면 자동으로 채우지 않음
    static let strictLimit: Float = 0.6
    static let gap: Float = 0.1        // 두 번째 후보와 이만큼은 벌어져야 믿음
    static let looseLimit: Float = 0.9 // 후보로 보여 줄 최대 거리
    static let wideLimit: Float = 1.0  // 참고로 보여 줄 최대 거리
    static let shown = 8               // 보여 줄 후보의 수

    /// 그림을 받는 데 쓰는 최대 시간. 다 못 받으면 받은 것까지만 비교하고, 나머지는 다음에 이어서 받습니다.
    static let maxSeconds: TimeInterval = 240

    private let store: CatalogStore
    private let fetch: Fetch
    private let describe: ArtworkMatcher.Describe
    private let famous: [CatalogEntry]
    private var known: [String: ArtworkMatcher.Work]?
    private var savedDetails: [String: CatalogWork]?
    private var details: [String: CatalogWork] {
        get { savedDetails ?? store.load("works") ?? [:] }
        set { savedDetails = newValue }
    }
    private var pictures: [String: Data] = [:]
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
        known = nil
        savedDetails = nil
        pictures = [:]
        store.clear()
    }

    /// 받아 둔 자료의 크기
    func size() -> Int64 { store.size() }

    /// 소장품을 물어봐도 되는 곳. 앱에 든 공개 미술관만이며, 직접 등록한 장소(작업실 등)는 해당하지 않습니다.
    static func publicMuseum(near point: Coordinate?) -> Museum? { point.flatMap { nearestMuseum(to: $0, in: MuseumDirectory.all) } }

    // MARK: 비교할 그림 준비

    /// 미술관 소장품 목록과 작은 그림을 준비합니다. 한 번 받은 것은 다시 받지 않습니다.
    /// - Parameters:
    ///   - artists: 특별전 작가의 번호. 다른 곳에서 빌려 온 작품도 알아볼 수 있게 이 작가의 작품을 더 받습니다.
    ///   - isWide: 덜 알려진 소장품과 널리 알려진 그림까지 받습니다.
    func prepare(near point: Coordinate?, artists: [String] = [], isWide: Bool = false, progress: @MainActor @Sendable (Int, Int) -> Void = { _, _ in }) async {
        guard Self.isOn else { return }
        let started = clearCount
        let museum = Self.publicMuseum(near: point)?.coordinate
        var wanted = await works(by: artists)
        wanted += await collection(near: museum, isWide: isWide)
        guard started == clearCount else { return }
        // 소장품 자료가 적은 곳(기획전 위주의 전시장 등)은 널리 알려진 그림과도 비교합니다.
        if isWide || wanted.count < 100 { wanted += famous }
        if known == nil { known = store.works() }
        var seen = Set(known?.keys.map { $0 } ?? [])
        let missing = wanted.filter { seen.insert($0.id).inserted }
        guard !missing.isEmpty else { return }

        await progress(0, missing.count)
        let deadline = Date.now.addingTimeInterval(Self.maxSeconds)
        var done = 0, failures = 0, isStopped = false, next = missing.startIndex
        await withTaskGroup(of: (String, ArtworkMatcher.Work?).self) { group in
            func add() {
                guard next < missing.endIndex, failures < 12, !isStopped else { return } // 인터넷이 끊겼거나 제한에 걸리면 그만둡니다.
                let entry = missing[next], fetch = fetch, describe = describe
                next += 1
                group.addTask { (entry.id, await Self.work(of: entry, fetch: fetch, describe: describe)) }
            }
            for _ in 0..<4 { add() }
            for await (id, work) in group {
                done += 1
                if started != clearCount { isStopped = true }
                if let work, !isStopped { known?[id] = work; failures = 0 } else { failures += 1 }
                await progress(done, missing.count)
                if Task.isCancelled || Date.now > deadline { isStopped = true }
                add()
            }
        }
        if started == clearCount { store.save(known ?? [:]) }
    }

    private static func picture(_ file: String, width: Int = 330, fetch: Fetch) async -> Data? {
        let hash = Insecure.MD5.hash(data: Data(file.replacingOccurrences(of: " ", with: "_").utf8)).map { String(format: "%02x", $0) }.joined()
        guard let url = Wikidata.thumbnailURL(file: file, md5: hash, width: width) else { return nil }
        return try? await fetch(url)
    }

    private static func work(of entry: CatalogEntry, fetch: Fetch, describe: @escaping ArtworkMatcher.Describe) async -> ArtworkMatcher.Work? {
        guard let data = await picture(entry.file, fetch: fetch), let image = UIImage(data: data)?.cgImage else { return nil }
        return try? await VisionQueue.run { try ArtworkMatcher.work(of: image, describe: describe) }
    }

    /// 화면에 보여 줄 그림. 큰 그림이 없으면 작은 그림을 씁니다.
    func picture(of work: CatalogWork, isLarge: Bool) async -> Data? {
        guard Self.isOn, !work.image.isEmpty else { return nil }
        let key = "\(isLarge)|\(work.image)"
        if let saved = pictures[key] { return saved }
        var data = isLarge ? await Self.picture(work.image, width: 960, fetch: fetch) : nil
        if data == nil { data = await Self.picture(work.image, fetch: fetch) }
        guard let data, UIImage(data: data) != nil else { return nil }
        if pictures.count > 60 { pictures = [:] }
        pictures[key] = data
        return data
    }

    /// 도감에 있는 이 작품의 전체 그림. 일부만 찍은 사진 옆에 보여 줍니다.
    func wholePicture(of id: String, near point: Coordinate?) async -> Data? {
        guard Self.isOn else { return nil }
        if let work = await works([id]).first, let data = await picture(of: work, isLarge: false) { return data }
        let entries = await collection(near: Self.publicMuseum(near: point)?.coordinate) + famous
        guard let entry = entries.first(where: { $0.id == id }), let data = await Self.picture(entry.file, fetch: fetch), UIImage(data: data) != nil else { return nil }
        return data
    }

    private func collection(near point: Coordinate?, isWide: Bool = false) async -> [CatalogEntry] {
        guard let point else { return [] }
        return await saved(CatalogStore.name(isWide ? "wide" : "museum", point), from: Wikidata.collectionURL(near: point, limit: isWide ? 1500 : 500), Wikidata.decodeCollection)
    }

    private func works(by artists: [String]) async -> [CatalogEntry] {
        guard !artists.isEmpty else { return [] }
        return await saved("artist_" + artists.sorted().joined(separator: "_"), from: Wikidata.worksURL(by: artists, limit: 250), Wikidata.decodeCollection)
    }

    /// 이 미술관 소장품의 작가들. 전시회 이름이 작가 이름인지 알아보는 데 씁니다.
    func artists(near point: Coordinate?) async -> [CatalogArtist] {
        guard Self.isOn, let point = Self.publicMuseum(near: point)?.coordinate else { return [] }
        return await saved(CatalogStore.name("artists", point), from: Wikidata.artistsURL(near: point), Wikidata.decodeArtists)
    }

    /// 이 미술관 소장품으로 알려진 작품 번호
    func owned(near point: Coordinate?) async -> Set<String> {
        guard Self.isOn else { return [] }
        return Set(await collection(near: Self.publicMuseum(near: point)?.coordinate).map(\.id))
    }

    /// 작품마다 이 전시회들 가운데 어디에 나왔는지
    func shown(_ works: [String], in shows: [String]) async -> [String: Set<String>] {
        guard Self.isOn, let url = Wikidata.shownURL(works, in: shows), let data = try? await fetch(url) else { return [:] }
        return (try? Wikidata.decodeShown(data)) ?? [:]
    }

    /// 받아 둔 것이 있으면 그것을, 없으면 받아서 보관합니다.
    private func saved<Item: Codable>(_ name: String, from url: URL?, _ decode: (Data) throws -> [Item]) async -> [Item] {
        if let saved: [Item] = store.load(name) { return saved }
        let started = clearCount
        guard let url, let data = try? await fetch(url), started == clearCount, let items = try? decode(data) else { return [] }
        store.save(items, as: name)
        return items
    }

    /// 작가들의 한국어·원어·영어 이름(받아 둔 것은 다시 받지 않습니다)
    func names(of ids: [String]) async -> [CatalogArtist] {
        guard Self.isOn, !ids.isEmpty else { return [] }
        var known: [String: CatalogArtist] = store.load("names") ?? [:]
        let missing = ids.filter { known[$0] == nil }, started = clearCount
        for start in stride(from: 0, to: missing.count, by: 40) {
            guard let url = Wikidata.artistNamesURL(Array(missing[start..<min(start + 40, missing.count)])), let data = try? await fetch(url), started == clearCount,
                  let artists = try? Wikidata.decodeArtistNames(data) else { break }
            for artist in artists { known[artist.id] = artist }
            store.save(known, as: "names")
        }
        return ids.compactMap { known[$0] }
    }

    // MARK: 찾기

    func identify(_ preview: Data, strict: Bool = false) async -> Found {
        await found(from: near(preview), strict: strict)
    }

    /// 비슷한 그림을 가까운 순서로. 제목 등은 found에서 가져옵니다(여러 장이면 works로 한꺼번에 받아 두면 빠릅니다).
    func near(_ preview: Data) async -> [Near] {
        guard Self.isOn else { return [] }
        if known == nil { known = store.works() }
        guard let known, !known.isEmpty, let image = UIImage(data: preview)?.cgImage else { return [] }
        let describe = describe
        guard let queries = try? await VisionQueue.run({ ArtworkMatcher.queryVectors(of: image, describe: describe) }) else { return [] }
        func rank(_ queries: [ArtworkMatcher.Vector]) -> [Near] {
            let all = known.map { (id: $0.key, match: ArtworkMatcher.compare(queries, to: $0.value)) }.sorted { $0.match.distance < $1.match.distance }
            return all.prefix(Self.shown).filter { $0.match.distance < Self.wideLimit }
                .map { Near(id: $0.id, distance: $0.match.distance, isPart: $0.match.isPart, isDistant: $0.match.distance >= Self.looseLimit) }
        }
        let first = rank(queries)
        guard !confidentMatch(first.map(\.distance), limit: Self.strictLimit, gap: Self.gap),
              let focus = try? await VisionQueue.run({ ArtworkMatcher.focusVectors(of: image, describe: describe) }), !focus.isEmpty else { return first }
        // 많이 닮은 넷은 그대로 앞에 두고, 가운데를 좁혀 보았을 때 닮은 그림을 그 뒤에 더합니다.
        let head = first.prefix(4).filter { !$0.isDistant }, extra = rank(focus).filter { new in !head.contains { $0.id == new.id } }.prefix(4).map { new -> Near in var new = new; new.isExtra = true; return new }
        let rest = first.dropFirst(head.count).filter { old in !extra.contains { $0.id == old.id } }
        return Array((head + extra + rest).prefix(Self.shown))
    }

    func found(from near: [Near], strict: Bool = false) async -> Found {
        guard !near.isEmpty else { return Found() }
        let matches = Dictionary(near.map { ($0.id, $0) }) { first, _ in first }
        let works = await works(near.map(\.id)).map { work in
            var work = work
            work.isPart = matches[work.id]?.isPart == true
            work.isDistant = matches[work.id]?.isDistant == true
            return work
        }
        let isSure = !near[0].isExtra && confidentMatch(near.filter { !$0.isExtra }.prefix(4).map(\.distance), limit: strict ? Self.strictLimit : Self.limit, gap: Self.gap)
        return Found(best: isSure ? works.first { $0.id == near[0].id } : nil, candidates: works, isMissingDetails: works.isEmpty)
    }

    /// 그림에 그려진 것들의 이름
    func depicted(in id: String) async -> [String] {
        guard Self.isOn, let url = Wikidata.depictsURL(id), let data = try? await fetch(url) else { return [] }
        return (try? Wikidata.decodeDepicts(data)) ?? []
    }

    /// 번호로 제목·작가·연도 등을 가져옵니다(주어진 순서대로).
    func works(_ ids: [String]) async -> [CatalogWork] {
        guard Self.isOn else { return [] }
        if savedDetails == nil { savedDetails = details }
        var seen = Set<String>()
        let missing = ids.filter { details[$0] == nil && seen.insert($0).inserted }
        let started = clearCount
        for start in stride(from: 0, to: missing.count, by: 30) {
            guard let url = Wikidata.detailURL(Array(missing[start..<min(start + 30, missing.count)])), let data = try? await fetch(url), started == clearCount,
                  let works = try? Wikidata.decodeDetails(data) else { break }
            for work in works { details[work.id] = work }
            store.save(details, as: "works")
        }
        return ids.compactMap { details[$0] }
    }

    /// 제목이나 작가 이름으로 찾습니다.
    func search(_ text: String) async throws -> [CatalogWork] {
        guard Self.isOn, let url = Wikidata.searchURL(text) else { return [] }
        return await works(try Wikidata.decodeCollection(await fetch(url)).map(\.id))
    }
}

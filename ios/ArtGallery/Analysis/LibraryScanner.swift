// 사진 보관함을 훑어 미술관 방문을 찾아냅니다. 새 사진과 바뀐 사진만 분석합니다.
import Foundation
import GalleryCore
import Observation
import Photos
import SwiftData
import UIKit

struct ScanProgress: Sendable, Equatable {
    var done = 0
    var total = 0
    /// 원본이 iCloud에만 있어 이번에 보지 못한 사진. 다음에 다시 시도합니다.
    var skipped = 0
}

/// 화면이 보는 상태
@MainActor @Observable
final class LibraryScanner {
    private(set) var isScanning = false
    private(set) var progress = ScanProgress()
    private(set) var suggestions: [VisitSuggestion] = []
    private(set) var errorMessage: String?
    private var task: Task<Void, Never>?
    private let container: ModelContainer

    init(container: ModelContainer) { self.container = container }

    func start() {
        guard !isScanning else { return }
        isScanning = true
        errorMessage = nil
        progress = ScanProgress()
        let container = container
        task = Task {
            defer { isScanning = false }
            // @ModelActor는 만들어진 곳에서 일하므로, 화면이 멈추지 않게 뒤에서 만듭니다.
            let worker = await Task.detached(priority: .utility) { ScanWorker(modelContainer: container) }.value
            do {
                try await worker.scan { [weak self] progress in await self?.update(progress) }
            } catch is CancellationError {
                // 멈춘 곳까지의 결과는 남아 있고, 다음에 이어서 합니다.
            } catch {
                errorMessage = "사진을 분석하지 못했습니다. (\(error.localizedDescription))"
            }
            await refreshSuggestions()
        }
    }

    func stop() { task?.cancel() }

    private func update(_ value: ScanProgress) { progress = value }

    func refreshSuggestions() async {
        let container = container
        let worker = await Task.detached(priority: .userInitiated) { ScanWorker(modelContainer: container) }.value
        suggestions = (try? await worker.suggestions()) ?? []
    }

    func dismiss(_ suggestion: VisitSuggestion) async {
        suggestions.removeAll { $0.id == suggestion.id }
        let container = container
        let worker = await Task.detached { ScanWorker(modelContainer: container) }.value
        try? await worker.setDismissed(suggestion.photos.map(\.id), true)
    }

    /// 저장이 끝난 뒤, 뺀 사진이 다시 제안되지 않게 합니다.
    func finishReview(excluded: [String]) async {
        let container = container
        let worker = await Task.detached { ScanWorker(modelContainer: container) }.value
        try? await worker.setDismissed(excluded, true)
        await refreshSuggestions()
    }

    func restoreDismissed() async {
        let container = container
        let worker = await Task.detached { ScanWorker(modelContainer: container) }.value
        try? await worker.restoreDismissed()
        await refreshSuggestions()
    }
}

/// 뒤에서 일하는 부분
@ModelActor
actor ScanWorker {
    /// 분석 방법을 크게 바꿔 전부 다시 보고 싶을 때만 올립니다.
    static let version = 2
    private static let batch = 40

    /// 사진 한 장을 보고 종류와 전시물인지를 정합니다. 시험에서는 정해 둔 답으로 바꿔 끼웁니다.
    typealias Look = @Sendable (CGImage, _ isInMuseum: Bool) throws -> (kind: PhotoKind, isArt: Bool)

    func scan(look: @escaping Look = { try VisionAnalyzer.look(at: $0, isInMuseum: $1) }, report: @Sendable (ScanProgress) async -> Void) async throws {
        var assets: [String: PHAsset] = [:]
        var stamps: [AssetStamp] = []
        let options = PHFetchOptions()
        options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)] // 최근 사진부터
        PHAsset.fetchAssets(with: .image, options: options).enumerateObjects { asset, _, _ in
            // 스크린샷은 뺍니다. 검색 조건(predicate)으로 거르면 일반 사진까지 빠져서 여기서 직접 거릅니다.
            if asset.mediaSubtypes.contains(.photoScreenshot) { return }
            assets[asset.localIdentifier] = asset
            stamps.append(AssetStamp(id: asset.localIdentifier, modifiedAt: asset.modificationDate))
        }

        var records = Dictionary(try modelContext.fetch(FetchDescriptor<ScanRecord>()).map { ($0.assetID, $0) }) { first, _ in first }
        let diff = LibraryDiff(current: stamps, known: records.mapValues { ($0.modifiedAt, $0.version) }, version: Self.version)

        // "선택한 사진만"일 때는 안 보인다고 지워진 것이 아니므로 기록을 남겨 둡니다.
        if PHPhotoLibrary.authorizationStatus(for: .readWrite) == .authorized {
            for id in diff.gone { if let record = records.removeValue(forKey: id) { modelContext.delete(record) } }
        }

        // 구분 기준이 바뀌었으면 예전에 적어 둔 시각과 위치부터 지우고 새로 봅니다.
        for record in records.values where record.version != Self.version { record.forget() }
        try modelContext.save()

        let museums = try allMuseums()
        var progress = ScanProgress(total: diff.toAnalyze.count)
        await report(progress)
        for (index, id) in diff.toAnalyze.enumerated() {
            if Task.isCancelled {
                try modelContext.save()
                throw CancellationError()
            }
            guard let asset = assets[id] else { continue }
            let record = records[id] ?? ScanRecord(assetID: id)
            if record.modelContext == nil { modelContext.insert(record) }
            if await !analyze(asset, into: record, museums: museums, look: look) { progress.skipped += 1 }

            progress.done = index + 1
            if progress.done % Self.batch == 0 || progress.done == progress.total {
                try modelContext.save()
                await report(progress)
            }
        }
        try forgetStrayLabels()
        try modelContext.save()
    }

    /// 전시물 곁에서 찍지 않은 글자 사진(영수증·문서 등)의 시각과 위치를 지웁니다.
    private func forgetStrayLabels() throws {
        let records = try modelContext.fetch(FetchDescriptor<ScanRecord>())
        let kept = Set(VisitPlanner.exhibits(in: records.compactMap(\.scanned)).map(\.id))
        for record in records where record.takenAt != nil && !kept.contains(record.assetID) { record.forget() }
    }

    /// 사진을 볼 수 없었으면 false. 그림·전시물과 명판일 때만 시각과 위치를 적고, 나머지는 "봤음"만 적습니다.
    private func analyze(_ asset: PHAsset, into record: ScanRecord, museums: [Museum], look: @escaping Look) async -> Bool {
        record.forget()
        record.modifiedAt = asset.modificationDate
        record.version = 0
        let point = asset.location.map { Coordinate(latitude: $0.coordinate.latitude, longitude: $0.coordinate.longitude) }
        let isInMuseum = point.flatMap { nearestMuseum(to: $0, in: museums) } != nil
        guard let image = await AssetLoader.image(for: asset, maxPixels: 768, network: false)?.cgImage,
              let seen = try? await VisionQueue.run({ try look(image, isInMuseum) }) else { return false }
        record.version = Self.version
        guard seen.isArt || seen.kind == .label else { return true }
        record.kindRaw = seen.kind.rawValue
        record.looksLikeArt = seen.isArt
        record.takenAt = asset.creationDate
        record.latitude = asset.location?.coordinate.latitude
        record.longitude = asset.location?.coordinate.longitude
        record.width = asset.pixelWidth
        record.height = asset.pixelHeight
        return true
    }

    private func allMuseums() throws -> [Museum] {
        let places = try modelContext.fetch(FetchDescriptor<Place>()).map(\.museum)
        let known = Set(places.map(\.id))
        return places + MuseumDirectory.all.filter { !known.contains($0.id) }
    }

    /// 아직 저장하거나 넘기지 않은 사진으로 방문을 제안합니다.
    func suggestions() throws -> [VisitSuggestion] {
        let saved = try modelContext.fetch(FetchDescriptor<ArtPhoto>())
        let savedIDs = Set(saved.compactMap(\.localID))
        let savedPrints = Set(saved.compactMap(\.fingerprint)) // 기기를 바꿔 주소가 달라져도 다시 제안하지 않게
        let pending = try modelContext.fetch(FetchDescriptor<ScanRecord>(predicate: #Predicate { !$0.isDismissed })).filter { record in
            !savedIDs.contains(record.assetID)
                && !(PhotoFingerprint(takenAt: record.takenAt, width: record.width, height: record.height).map(savedPrints.contains) ?? false)
        }
        return VisitPlanner.plan(pending.compactMap(\.scanned), museums: try allMuseums())
    }

    func setDismissed(_ ids: [String], _ value: Bool) throws {
        let ids = Set(ids)
        for record in try modelContext.fetch(FetchDescriptor<ScanRecord>()) where ids.contains(record.assetID) { record.isDismissed = value }
        try modelContext.save()
    }

    func restoreDismissed() throws {
        for record in try modelContext.fetch(FetchDescriptor<ScanRecord>(predicate: #Predicate { $0.isDismissed })) { record.isDismissed = false }
        try modelContext.save()
    }
}

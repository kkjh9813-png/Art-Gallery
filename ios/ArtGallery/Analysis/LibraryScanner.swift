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
    /// 기록을 고치는 곳은 하나만 둡니다. 여럿이면 분석하는 동안 넘긴 표시를 옛 값으로 덮을 수 있습니다.
    private var worker: ScanWorker?
    /// 넘기기를 누른 사진. 저장이 끝나기 전에 만들어진 옛 제안이 화면에 되살아나지 않게 합니다.
    private var justSkipped: Set<String> = []

    init(container: ModelContainer) { self.container = container }

    private func readyWorker() async -> ScanWorker {
        if let worker { return worker }
        let container = container
        // @ModelActor는 만들어진 곳에서 일하므로, 화면이 멈추지 않게 뒤에서 만듭니다.
        let made = await Task.detached(priority: .utility) { ScanWorker(modelContainer: container) }.value
        if let worker { return worker }
        worker = made
        return made
    }

    /// - Parameter again: 이미 본 사진까지 처음부터 다시 봅니다. 저장한 작품과 넘긴 방문은 그대로입니다.
    func start(again: Bool = false) {
        guard !isScanning else { return }
        isScanning = true
        errorMessage = nil
        progress = ScanProgress()
        task = Task {
            defer { isScanning = false }
            let worker = await readyWorker()
            do {
                try await worker.scan(again: again) { [weak self] progress in await self?.update(progress) }
            } catch is CancellationError {
                // 멈춘 곳까지의 결과는 남아 있고, 다음에 이어서 합니다.
            } catch {
                errorMessage = "사진을 분석하지 못했습니다. (\(error.localizedDescription))"
            }
            await refreshSuggestions()
        }
    }

    func stop() { task?.cancel() }

    /// 모든 기록을 지우기 전에 하던 일을 끝내고 손을 뗍니다.
    func halt() async {
        task?.cancel()
        await task?.value
        worker = nil
        justSkipped = []
    }

    private func update(_ value: ScanProgress) async {
        progress = value
        if value.done > 0, value.done % 200 == 0 { await refreshSuggestions() } // 오래 걸리면 찾은 것부터 보여 줍니다.
    }

    func refreshSuggestions() async {
        let found = (try? await readyWorker().suggestions()) ?? []
        suggestions = found.filter { visit in !visit.photos.contains { justSkipped.contains($0.id) } }
    }

    func dismiss(_ suggestion: VisitSuggestion) async {
        let ids = suggestion.photos.map(\.id)
        justSkipped.formUnion(ids)
        suggestions.removeAll { $0.id == suggestion.id }
        do { try await readyWorker().setDismissed(ids, true) } catch {
            errorMessage = "넘긴 것을 저장하지 못했어요. 저장 공간을 확인해 주세요."
        }
    }

    /// 저장이 끝난 뒤, 뺀 사진이 다시 제안되지 않게 합니다.
    func finishReview(excluded: [String]) async {
        try? await readyWorker().setDismissed(excluded, true)
        await refreshSuggestions()
    }

    /// 지운 기록의 사진을 다시 제안하지 않게 합니다.
    func forget(_ photos: [RecordDeletion.Photo]) async {
        do { try await readyWorker().skip(photos) } catch { errorMessage = "지운 사진을 기억하지 못했어요. 다시 제안될 수 있어요." }
        await refreshSuggestions()
    }

    func restoreDismissed() async {
        justSkipped = []
        try? await readyWorker().restoreDismissed()
        await refreshSuggestions()
    }
}

/// 뒤에서 일하는 부분
@ModelActor
actor ScanWorker {
    /// 분석 방법을 크게 바꿔 전부 다시 보고 싶을 때만 올립니다.
    static let version = 3
    private static let batch = 40

    /// 사진 한 장을 보고 종류와 전시물인지를 정합니다. 시험에서는 정해 둔 답으로 바꿔 끼웁니다.
    typealias Look = @Sendable (CGImage, _ isInMuseum: Bool) throws -> (kind: PhotoKind, isArt: Bool)

    /// 지운 기록의 사진이 언제 어디서 찍은 것인지 사진 보관함에서 읽습니다. 시험에서는 정해 둔 답으로 바꿔 끼웁니다.
    typealias Find = @Sendable ([String]) -> [String: PhotoShot]

    func scan(again: Bool = false, look: @escaping Look = { try VisionAnalyzer.look(at: $0, isInMuseum: $1) }, report: @Sendable (ScanProgress) async -> Void) async throws {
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
        if again { for record in records.values { record.version = 0 } } // 도중에 멈춰도 다음에 이어서 봅니다.
        let diff = LibraryDiff(current: stamps, known: records.mapValues { ($0.modifiedAt, $0.version) }, version: Self.version)

        // "선택한 사진만"일 때는 안 보인다고 지워진 것이 아니므로 기록을 남겨 둡니다.
        if PHPhotoLibrary.authorizationStatus(for: .readWrite) == .authorized {
            for id in diff.gone { if let record = records.removeValue(forKey: id) { modelContext.delete(record) } }
        }

        // 구분 기준이 바뀌었으면 예전에 적어 둔 시각과 위치부터 지우고 새로 봅니다.
        for record in records.values where record.version != Self.version && record.version != 0 && !record.isDismissed { record.forget() }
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
        for record in records where record.takenAt != nil && !record.isDismissed && !kept.contains(record.assetID) { record.forget() }
    }

    /// 사진을 볼 수 없었으면 false. 그림·전시물과 명판일 때만 시각과 위치를 적고, 나머지는 "봤음"만 적습니다.
    private func analyze(_ asset: PHAsset, into record: ScanRecord, museums: [Museum], look: @escaping Look) async -> Bool {
        record.modifiedAt = asset.modificationDate
        // 넘긴 사진은 다시 보지 않습니다. 언제 어디서였는지를 남겨 두어야 그 방문을 다시 제안하지 않을 수 있습니다.
        if record.isDismissed { record.version = Self.version; return true }
        record.forget()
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
        let places = try ModelContext(modelContainer).fetch(FetchDescriptor<Place>()).map(\.museum)
        let known = Set(places.map(\.id))
        return places + MuseumDirectory.all.filter { !known.contains($0.id) }
    }

    /// 아직 저장하거나 넘기지 않은 방문을 제안합니다.
    func suggestions(find: Find = { AssetLoader.shots($0) }) throws -> [VisitSuggestion] {
        let photos = try ModelContext(modelContainer).fetch(FetchDescriptor<ArtPhoto>()) // 화면에서 방금 바꾼 내용까지 읽으려고 새로 엽니다.
        let savedIDs = Set(photos.compactMap(\.localID))
        let savedPrints = Set(photos.compactMap(\.fingerprint)) // 기기를 바꿔 주소가 달라져도 다시 제안하지 않게
        var saved = Set<String>(), skipped = Set<String>(), scanned: [ScannedPhoto] = []
        let records = try modelContext.fetch(FetchDescriptor<ScanRecord>())
        // 지운 방문에서 사진이 더 발견돼도 다시 제안하지 않으려면, 그 방문이 언제 어디였는지를 알아야 합니다.
        let shots = find(records.filter(\.isErased).map(\.assetID))
        for record in records {
            let erased = record.isErased ? shots[record.assetID].map {
                ScannedPhoto(id: record.assetID, takenAt: $0.takenAt, coordinate: $0.coordinate, kind: PhotoKind(rawValue: record.kindRaw) ?? .art, looksLikeArt: record.looksLikeArt)
            } : nil
            guard var photo = record.scanned ?? erased else { continue }
            if savedIDs.contains(record.assetID) || PhotoFingerprint(takenAt: record.takenAt, width: record.width, height: record.height).map(savedPrints.contains) ?? false {
                saved.insert(photo.id)
            } else if record.isDismissed { skipped.insert(photo.id) }
            if record.isDismissed && photo.kind != .label { photo.looksLikeArt = true }
            scanned.append(photo)
        }
        return VisitPlanner.pending(scanned, saved: saved, skipped: skipped, museums: try allMuseums())
    }

    func setDismissed(_ ids: [String], _ value: Bool) throws {
        let ids = Set(ids)
        for record in try modelContext.fetch(FetchDescriptor<ScanRecord>()) where ids.contains(record.assetID) { record.isDismissed = value }
        try modelContext.save()
    }

    /// 지운 기록의 사진: 주소와 종류, "넘김" 표시만 남기고 언제 어디서 찍었는지는 지웁니다. 아직 분석하지 않은 사진이면 새로 만들어 둡니다.
    func skip(_ photos: [RecordDeletion.Photo]) throws {
        let records = Dictionary(try modelContext.fetch(FetchDescriptor<ScanRecord>()).map { ($0.assetID, $0) }) { first, _ in first }
        for photo in photos {
            let record = records[photo.id] ?? ScanRecord(assetID: photo.id)
            if record.modelContext == nil { modelContext.insert(record) }
            record.forget()
            record.isDismissed = true
            record.version = Self.version
            record.kindRaw = photo.kind.rawValue
            record.looksLikeArt = photo.kind != .label
        }
        try modelContext.save()
    }

    func restoreDismissed(find: Find = { AssetLoader.shots($0) }) throws {
        let records = try modelContext.fetch(FetchDescriptor<ScanRecord>(predicate: #Predicate { $0.isDismissed }))
        let shots = find(records.filter(\.isErased).map(\.assetID))
        for record in records {
            if record.isErased {
                if let shot = shots[record.assetID] { record.fill(shot) } else { record.forget(); record.version = 0 } // 지금 볼 수 없으면 다음에 새로 봅니다.
            }
            record.isDismissed = false
        }
        try modelContext.save()
    }
}

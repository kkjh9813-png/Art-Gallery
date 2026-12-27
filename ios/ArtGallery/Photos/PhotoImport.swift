// 고른 사진을 "저장 전 초안"으로 바꾸고, 확인이 끝나면 작품으로 저장합니다.
import Foundation
import GalleryCore
import ImageIO
import Photos
import PhotosUI
import SwiftData
import SwiftUI

struct DraftPhoto: Identifiable, Sendable {
    let id = UUID()
    var assetID: String?
    var takenAt: Date?
    var coordinate: Coordinate?
    var width: Int
    var height: Int
    var kind: PhotoKind = .art
    var isIncluded = true
    var preview: Data
    /// 도감에서 찾은 후보(가까운 순)와 고른 작품
    var candidates: [CatalogWork] = []
    var chosen: CatalogWork?
}

enum PhotoImport {
    static let previewPixels: CGFloat = 1280

    // MARK: 초안 만들기

    static func draft(from asset: PHAsset, kind: PhotoKind = .art, included: Bool = true) async -> DraftPhoto? {
        guard let image = await AssetLoader.image(for: asset, maxPixels: previewPixels, network: true),
              let preview = image.jpegData(compressionQuality: 0.75) else { return nil }
        let point = asset.location.map { Coordinate(latitude: $0.coordinate.latitude, longitude: $0.coordinate.longitude) }
        return DraftPhoto(assetID: asset.localIdentifier, takenAt: asset.creationDate, coordinate: point,
                          width: asset.pixelWidth, height: asset.pixelHeight, kind: kind, isIncluded: included, preview: preview)
    }

    /// 사진 고르기 창에서 온 사진. 보관함 권한이 없어도 고른 사진은 읽을 수 있습니다.
    static func draft(from item: PhotosPickerItem) async -> DraftPhoto? {
        if let asset = AssetLoader.asset(item.itemIdentifier) { return await draft(from: asset) }
        guard let data = try? await item.loadTransferable(type: Data.self) else { return nil }
        return draft(from: data, assetID: item.itemIdentifier)
    }

    static func draft(from data: Data, assetID: String?) -> DraftPhoto? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let info = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let thumbnail = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                  kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true,
                  kCGImageSourceThumbnailMaxPixelSize: previewPixels,
              ] as CFDictionary),
              let preview = UIImage(cgImage: thumbnail).jpegData(compressionQuality: 0.75) else { return nil }
        let exif = info[kCGImagePropertyExifDictionary] as? [CFString: Any]
        let gps = info[kCGImagePropertyGPSDictionary] as? [CFString: Any]
        // 가로세로는 회전을 적용한 값으로 맞춥니다(PhotoKit과 같은 기준).
        let sideways = (info[kCGImagePropertyOrientation] as? Int ?? 1) >= 5
        let width = info[kCGImagePropertyPixelWidth] as? Int ?? 0, height = info[kCGImagePropertyPixelHeight] as? Int ?? 0
        return DraftPhoto(assetID: assetID, takenAt: exifDate(exif), coordinate: coordinate(gps),
                          width: sideways ? height : width, height: sideways ? width : height, preview: preview)
    }

    private static func exifDate(_ exif: [CFString: Any]?) -> Date? {
        guard let text = exif?[kCGImagePropertyExifDateTimeOriginal] as? String else { return nil }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        if let offset = exif?[kCGImagePropertyExifOffsetTimeOriginal] as? String {
            formatter.dateFormat = "yyyy:MM:dd HH:mm:ssXXXXX"
            if let date = formatter.date(from: text + offset) { return date }
        }
        formatter.dateFormat = "yyyy:MM:dd HH:mm:ss"
        return formatter.date(from: text)
    }

    private static func coordinate(_ gps: [CFString: Any]?) -> Coordinate? {
        guard let latitude = gps?[kCGImagePropertyGPSLatitude] as? Double, let longitude = gps?[kCGImagePropertyGPSLongitude] as? Double else { return nil }
        return Coordinate(latitude: gps?[kCGImagePropertyGPSLatitudeRef] as? String == "S" ? -latitude : latitude,
                          longitude: gps?[kCGImagePropertyGPSLongitudeRef] as? String == "W" ? -longitude : longitude)
    }

    // MARK: 자동 구분

    /// 사진 종류를 정합니다. 명판인지 보고, 앞 작품과 거의 같으면 추가 컷으로 봅니다.
    static func classify(_ drafts: [DraftPhoto]) async -> [PhotoKind] {
        await Task.detached(priority: .userInitiated) {
            var previous: (image: CGImage, date: Date?)?
            return drafts.map { draft in
                guard let image = UIImage(data: draft.preview)?.cgImage else { return draft.kind }
                if let signals = try? VisionAnalyzer.signals(of: image), PhotoClassifier.kind(for: signals) == .label { return .label }
                if let previous, let now = draft.takenAt, let before = previous.date,
                   let distance = try? VisionAnalyzer.distance(previous.image, image),
                   PhotoClassifier.isDetail(distance: distance, seconds: now.timeIntervalSince(before)) { return .detail }
                previous = (image, draft.takenAt)
                return .art
            }
        }.value
    }

    static func readLabel(_ preview: Data) async -> String {
        await Task.detached(priority: .userInitiated) {
            guard let image = UIImage(data: preview)?.cgImage else { return "" }
            return (try? VisionAnalyzer.readText(in: image)) ?? ""
        }.value
    }

    // MARK: 저장

    /// 작품 옆에 작게 찍힌 명판까지 읽을 수 있도록 원본에 가까운 크기로 봅니다.
    private static func readText(_ photo: DraftPhoto) async -> String {
        if let asset = AssetLoader.asset(photo.assetID), let image = await AssetLoader.image(for: asset, maxPixels: 3500, network: true)?.cgImage {
            return await Task.detached(priority: .userInitiated) { (try? VisionAnalyzer.readText(in: image)) ?? "" }.value
        }
        return await readLabel(photo.preview)
    }

    /// 묶음마다 작품 하나를 만들고 명판의 글로 제목·작가를 채웁니다.
    @MainActor @discardableResult
    static func save(_ drafts: [DraftPhoto], place: Place?, exhibition: Exhibition?, in context: ModelContext) async throws -> [Artwork] {
        var saved: [Artwork] = []
        for bundle in bundlePhotos(drafts.filter(\.isIncluded), kind: \.kind) {
            var texts: [String] = []
            for photo in bundle where photo.kind == .label { texts.append(await readText(photo)) }

            let main = bundle.first { $0.kind == .art } ?? bundle[0]
            var label = await OnDeviceWriter.parseLabel(texts.first ?? "")
            if texts.isEmpty, main.chosen == nil {
                // 명판을 따로 찍지 않았으면 작품 사진 안의 명판을 찾아봅니다. 작가나 재료까지 읽힐 때만 믿습니다.
                let text = await readText(main)
                let parsed = LabelParser.parse(text)
                if !parsed.title.isEmpty, !parsed.artist.isEmpty || !parsed.medium.isEmpty {
                    texts = [text]
                    label = parsed
                }
            }
            let artwork = Artwork(takenAt: main.takenAt, place: place, exhibition: exhibition)
            context.insert(artwork)
            for (order, draft) in bundle.enumerated() {
                let photo = ArtPhoto(draft: draft, order: order)
                context.insert(photo)
                photo.artwork = artwork
            }
            artwork.labelText = texts.filter { !$0.isEmpty }.joined(separator: "\n\n")
            artwork.fillEmpty(from: label) // 명판이 가장 정확하므로 먼저 채웁니다.
            if let work = main.chosen { artwork.fillEmpty(from: work) }
            saved.append(artwork)
        }
        try context.save()
        return saved
    }
}

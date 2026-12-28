// 고른 사진을 "저장 전 초안"으로 바꿉니다. 종류 구분과 명판 읽기는 PhotoReading, 저장은 ArtworkSaving에 있습니다.
import Foundation
import GalleryCore
import ImageIO
import Photos
import PhotosUI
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
    /// 사용자가 그림과 설명을 보고 맞다고 한 작품인지
    var isConfirmed = false
    /// 비슷한 그림은 찾았지만 제목 등을 받지 못했는지
    var isMissingDetails = false
    /// 상설·특별전 가운데 이 묶음에 넣은 까닭과, 확실하지 않아 확인받을 것인지
    var reason = ""
    var needsCheck = false
}

enum PhotoImport {
    static let previewPixels: CGFloat = 1280

    // MARK: 초안 만들기

    static func draft(from asset: PHAsset, kind: PhotoKind = .art) async -> DraftPhoto? {
        guard let image = await AssetLoader.image(for: asset, maxPixels: previewPixels, network: true),
              let preview = image.jpegData(compressionQuality: 0.75) else { return nil }
        let point = asset.location.map { Coordinate(latitude: $0.coordinate.latitude, longitude: $0.coordinate.longitude) }
        return DraftPhoto(assetID: asset.localIdentifier, takenAt: asset.creationDate, coordinate: point,
                          width: asset.pixelWidth, height: asset.pixelHeight, kind: kind, preview: preview)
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
}

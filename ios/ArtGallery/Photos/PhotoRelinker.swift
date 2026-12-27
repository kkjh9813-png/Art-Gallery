// 기기를 바꾸거나 백업에서 복원하면 사진 주소가 달라집니다. 저장된 기록을 지금 보관함의 사진과 다시 연결합니다.
import Foundation
import GalleryCore
import Photos
import SwiftData

struct RelinkResult: Sendable, Equatable {
    var relinked = 0
    var missing = 0
}

@ModelActor
actor PhotoRelinker {
    func run() throws -> RelinkResult {
        var result = RelinkResult()
        let saved = try modelContext.fetch(FetchDescriptor<ArtPhoto>()).filter { $0.localID != nil || $0.cloudID != nil }
        let present = Self.existing(saved.compactMap(\.localID))

        // 앞으로를 위해, 지금 보이는 사진의 iCloud 주소를 기록해 둡니다.
        let needCloudID = saved.filter { $0.cloudID == nil && present.contains($0.localID ?? "") }
        let cloudIDs = Self.cloudIDs(for: needCloudID.compactMap(\.localID))
        for photo in needCloudID { photo.cloudID = cloudIDs[photo.localID ?? ""] }

        var missing = saved.filter { !present.contains($0.localID ?? "") }

        // 1) iCloud 주소로 찾기
        let byCloud = Self.localIDs(for: missing.compactMap(\.cloudID))
        for photo in missing {
            if let id = byCloud[photo.cloudID ?? ""] {
                photo.localID = id
                result.relinked += 1
            }
        }
        missing.removeAll { byCloud[$0.cloudID ?? ""] != nil }

        // 2) 촬영 시각과 크기가 똑같은 사진이 딱 한 장이면 연결
        let fingerprints = Dictionary(uniqueKeysWithValues: missing.compactMap { photo in photo.fingerprint.map { (photo.uuid.uuidString, $0) } })
        if !fingerprints.isEmpty {
            let matches = relink(missing: fingerprints, candidates: Self.candidates(near: missing.compactMap(\.takenAt)))
            for photo in missing {
                if let id = matches[photo.uuid.uuidString] {
                    photo.localID = id
                    photo.cloudID = nil
                    result.relinked += 1
                }
            }
            missing.removeAll { matches[$0.uuid.uuidString] != nil }
        }
        result.missing = missing.count
        try modelContext.save()
        return result
    }

    private static func existing(_ ids: [String]) -> Set<String> {
        var found = Set<String>()
        PHAsset.fetchAssets(withLocalIdentifiers: ids, options: nil).enumerateObjects { asset, _, _ in found.insert(asset.localIdentifier) }
        return found
    }

    private static func cloudIDs(for localIDs: [String]) -> [String: String] {
        guard !localIDs.isEmpty else { return [:] }
        return PHPhotoLibrary.shared().cloudIdentifierMappings(forLocalIdentifiers: localIDs).compactMapValues { try? $0.get().stringValue }
    }

    private static func localIDs(for cloudIDs: [String]) -> [String: String] {
        guard !cloudIDs.isEmpty else { return [:] }
        let mappings = PHPhotoLibrary.shared().localIdentifierMappings(for: cloudIDs.map(PHCloudIdentifier.init(stringValue:)))
        return Dictionary(uniqueKeysWithValues: mappings.compactMap { key, value in (try? value.get()).map { (key.stringValue, $0) } })
    }

    private static func candidates(near dates: [Date]) -> [String: PhotoFingerprint] {
        guard let first = dates.min(), let last = dates.max() else { return [:] }
        let options = PHFetchOptions()
        options.predicate = NSPredicate(format: "creationDate >= %@ AND creationDate <= %@",
                                        first.addingTimeInterval(-1) as NSDate, last.addingTimeInterval(1) as NSDate)
        var found: [String: PhotoFingerprint] = [:]
        PHAsset.fetchAssets(with: .image, options: options).enumerateObjects { asset, _, _ in
            found[asset.localIdentifier] = PhotoFingerprint(takenAt: asset.creationDate, width: asset.pixelWidth, height: asset.pixelHeight)
        }
        return found
    }
}

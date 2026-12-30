// 사진 보관함(PhotoKit)과 만나는 유일한 곳. 읽기만 하며 원본을 고치거나 지우지 않습니다.
import GalleryCore
import Observation
import Photos
import UIKit

@MainActor @Observable
final class PhotoLibrary: NSObject, PHPhotoLibraryChangeObserver {
    private(set) var status = PHPhotoLibrary.authorizationStatus(for: .readWrite)
    /// 보관함이나 권한이 바뀔 때마다 1씩 커집니다. 화면이 이 값을 보고 새로 그립니다.
    private(set) var revision = 0
    private var isObserving = false

    var canRead: Bool { status == .authorized || status == .limited }
    var isLimited: Bool { status == .limited }

    func request() async {
        status = await PHPhotoLibrary.requestAuthorization(for: .readWrite)
        startObserving()
        revision += 1
    }

    /// 설정 앱에서 권한을 바꾸고 돌아온 경우까지 확인합니다.
    func refresh() {
        let now = PHPhotoLibrary.authorizationStatus(for: .readWrite)
        if now != status {
            status = now
            revision += 1
        }
        startObserving()
    }

    private func startObserving() {
        guard canRead, !isObserving else { return }
        isObserving = true
        PHPhotoLibrary.shared().register(self)
    }

    nonisolated func photoLibraryDidChange(_ changeInstance: PHChange) {
        Task { @MainActor in revision += 1 }
    }

    /// "선택한 사진만"일 때 고른 사진을 바꾸는 창
    func manageSelection() {
        guard let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first,
              var top = scene.keyWindow?.rootViewController else { return }
        while let next = top.presentedViewController { top = next }
        PHPhotoLibrary.shared().presentLimitedLibraryPicker(from: top)
    }
}

enum AssetLoader {
    static func asset(_ localID: String?) -> PHAsset? {
        guard let localID, PHPhotoLibrary.authorizationStatus(for: .readWrite) != .notDetermined else { return nil }
        return PHAsset.fetchAssets(withLocalIdentifiers: [localID], options: nil).firstObject
    }

    /// 사진 보관함에 적힌 시각과 위치를 그때그때 읽습니다. 앱에는 저장하지 않습니다.
    static func shots(_ ids: [String]) -> [String: PhotoShot] {
        guard !ids.isEmpty, [.authorized, .limited].contains(PHPhotoLibrary.authorizationStatus(for: .readWrite)) else { return [:] }
        var found: [String: PhotoShot] = [:]
        PHAsset.fetchAssets(withLocalIdentifiers: ids, options: nil).enumerateObjects { asset, _, _ in
            guard let takenAt = asset.creationDate else { return }
            let point = asset.location.map { Coordinate(latitude: $0.coordinate.latitude, longitude: $0.coordinate.longitude) }
            found[asset.localIdentifier] = PhotoShot(takenAt: takenAt, coordinate: point, width: asset.pixelWidth, height: asset.pixelHeight)
        }
        return found
    }

    /// - Parameter network: true면 iCloud에만 있는 원본을 이 아이폰으로 내려받습니다.
    static func image(for asset: PHAsset, maxPixels: CGFloat, network: Bool) async -> UIImage? {
        if let image = await request(asset, maxPixels, .highQualityFormat, network) { return image }
        // 원본이 iCloud에만 있으면 아이폰에 남아 있는 작은 사진이라도 씁니다.
        return await request(asset, maxPixels, .fastFormat, false)
    }

    private static func request(_ asset: PHAsset, _ maxPixels: CGFloat, _ mode: PHImageRequestOptionsDeliveryMode, _ network: Bool) async -> UIImage? {
        let options = PHImageRequestOptions()
        options.deliveryMode = mode // 두 방식 모두 결과가 정확히 한 번만 옵니다.
        options.resizeMode = .fast
        options.isNetworkAccessAllowed = network
        return await withCheckedContinuation { continuation in
            PHImageManager.default().requestImage(
                for: asset, targetSize: CGSize(width: maxPixels, height: maxPixels), contentMode: .aspectFit, options: options
            ) { image, _ in continuation.resume(returning: image) }
        }
    }
}

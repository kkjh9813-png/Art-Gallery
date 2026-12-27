// 원본 사진을 지금 볼 수 있는지, 못 본다면 왜인지
import Photos

enum PhotoAvailability {
    case available, noPermission, notSelected, deleted, neverLinked

    static func of(_ photo: ArtPhoto) -> PhotoAvailability {
        guard photo.localID != nil else { return .neverLinked }
        switch PHPhotoLibrary.authorizationStatus(for: .readWrite) {
        case .authorized: return AssetLoader.asset(photo.localID) == nil ? .deleted : .available
        case .limited: return AssetLoader.asset(photo.localID) == nil ? .notSelected : .available
        default: return .noPermission
        }
    }

    var message: String {
        switch self {
        case .available: "원본이 사진 보관함에 있습니다."
        case .noPermission: "사진 접근이 꺼져 있어 저장해 둔 미리보기를 보여 드립니다."
        case .notSelected: "이 앱에 허용한 사진이 아니거나 지워진 사진이라 미리보기를 보여 드립니다."
        case .deleted: "사진 보관함에서 지워진 사진이라 미리보기를 보여 드립니다."
        case .neverLinked: "원본과 연결되지 않은 사진이라 미리보기를 보여 드립니다."
        }
    }
}

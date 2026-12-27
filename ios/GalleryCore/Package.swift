// swift-tools-version: 5.9
// 화면·사진 보관함과 무관한 "규칙"만 모은 꾸러미. Apple 전용 기능을 쓰지 않아 안드로이드로 옮길 때 재사용하기 쉽습니다.
import PackageDescription

let package = Package(
    name: "GalleryCore",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [.library(name: "GalleryCore", targets: ["GalleryCore"])],
    targets: [
        .target(name: "GalleryCore"),
        .testTarget(name: "GalleryCoreTests", dependencies: ["GalleryCore"]),
    ]
)

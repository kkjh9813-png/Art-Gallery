import Foundation
import SwiftData

enum Storage {
    /// iCloud 동기화. 켜려면 유료 Apple Developer 계정에서 iCloud(CloudKit) 기능을 추가한 뒤 .automatic으로 바꿉니다.
    static let sync: ModelConfiguration.CloudKitDatabase = .none

    static func makeContainer(inMemory: Bool = false) throws -> ModelContainer {
        let gallery = Schema([Place.self, Exhibition.self, Artwork.self, ArtPhoto.self])
        let scan = Schema([ScanRecord.self])
        return try ModelContainer(
            for: Schema([Place.self, Exhibition.self, Artwork.self, ArtPhoto.self, ScanRecord.self]),
            configurations:
                ModelConfiguration("Gallery", schema: gallery, isStoredInMemoryOnly: inMemory, cloudKitDatabase: sync),
                ModelConfiguration("Scan", schema: scan, isStoredInMemoryOnly: inMemory, cloudKitDatabase: .none)
        )
    }
}

/// 앱 설정의 이름표
enum SettingKey {
    static let autoScan = "autoScan"
    static let appLock = "appLock"
}

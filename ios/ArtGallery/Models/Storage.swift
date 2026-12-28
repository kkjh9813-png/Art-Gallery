import Foundation
import SwiftData

enum Storage {
    /// iCloud 동기화. 켜려면 유료 Apple Developer 계정에서 iCloud(CloudKit) 기능을 추가한 뒤 .automatic으로 바꿉니다.
    static let sync: ModelConfiguration.CloudKitDatabase = .none

    /// 전에 쓰던 기록이 있는지. 없으면 새로 설치한 것입니다.
    static var hasRecords: Bool { FileManager.default.fileExists(atPath: ModelConfiguration("Gallery").url.path) }

    static func makeContainer(inMemory: Bool = false) throws -> ModelContainer {
        try FileManager.default.createDirectory(at: .applicationSupportDirectory, withIntermediateDirectories: true) // 처음 설치하면 폴더가 없습니다.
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
    static let isInstalled = "isInstalled"
    static let appLock = "appLock"
    static let hasOriginalTitles = "hasOriginalTitles"
    static let lookUp = "lookUp"
    static let showExhibition = "showExhibition"
}

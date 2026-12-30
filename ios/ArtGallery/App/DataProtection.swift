// 저장한 기록 파일을 아이폰이 잠긴 동안 열 수 없게 합니다(이미 열려 있던 파일은 마무리할 수 있음).
import Foundation

enum DataProtection {
    static let level = FileProtectionType.completeUnlessOpen

    /// 저장한 기록과, 다녀온 미술관이 드러나는 임시 자료
    static func applyToAll() {
        apply()
        apply(to: CatalogStore.standardFolder)
    }

    /// 저장소가 파일을 새로 만들 때 기본 수준으로 돌아갈 수 있어, 앱을 켤 때와 나갈 때마다 다시 확인합니다.
    static func apply(to folder: URL = .applicationSupportDirectory) {
        let files = FileManager.default
        let inside = files.enumerator(at: folder, includingPropertiesForKeys: nil)?.compactMap { $0 as? URL } ?? []
        for url in [folder] + inside {
            let now = (try? files.attributesOfItem(atPath: url.path))?[.protectionKey] as? FileProtectionType
            if now == level || now == .complete { continue }
            try? files.setAttributes([.protectionKey: level], ofItemAtPath: url.path)
        }
    }
}

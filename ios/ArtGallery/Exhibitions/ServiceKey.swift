// 공공데이터포털 인증키 보관. 이 아이폰의 키체인에만 두고, 백업으로 다른 기기에 옮겨지지 않습니다.
import Foundation
import GalleryCore
import Security

enum ServiceKey {
    private static let item: [CFString: Any] = [kSecClass: kSecClassGenericPassword, kSecAttrService: "ArtGallery.data.go.kr", kSecAttrAccount: "serviceKey"]

    static func load() -> String? {
        var result: CFTypeRef?
        let query = item.merging([kSecReturnData: true]) { $1 }
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess, let data = result as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    /// 키체인은 앱을 지워도 남습니다. 지웠다가 새로 설치했으면 예전 인증키를 지웁니다.
    static func clearAfterReinstall(hasRecords: Bool, settings: UserDefaults = .standard) {
        guard !settings.bool(forKey: SettingKey.isInstalled) else { return }
        if !hasRecords { _ = save("") }
        settings.set(true, forKey: SettingKey.isInstalled)
    }

    /// 빈 글이면 지웁니다.
    static func save(_ text: String) -> Bool {
        let status = SecItemDelete(item as CFDictionary)
        let key = CultureInfo.cleanKey(text)
        guard !key.isEmpty else { return status == errSecSuccess || status == errSecItemNotFound }
        let new = item.merging([kSecValueData: Data(key.utf8), kSecAttrAccessible: kSecAttrAccessibleWhenUnlockedThisDeviceOnly]) { $1 }
        return SecItemAdd(new as CFDictionary, nil) == errSecSuccess
    }
}

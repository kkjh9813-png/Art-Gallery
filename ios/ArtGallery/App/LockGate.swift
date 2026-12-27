// Face ID 잠금. 켜 두면 앱을 다시 열 때마다 본인 확인을 하고, 앱 전환 화면에서도 내용을 가립니다.
import LocalAuthentication
import SwiftUI

struct LockGate<Content: View>: View {
    @AppStorage(SettingKey.appLock) private var isEnabled = false
    @Environment(\.scenePhase) private var phase
    @State private var isUnlocked = false
    @ViewBuilder let content: Content

    var body: some View {
        content
            .overlay {
                if isEnabled && (!isUnlocked || phase != .active) {
                    ZStack {
                        Rectangle().fill(.background).ignoresSafeArea()
                        VStack(spacing: 16) {
                            Image(systemName: "lock.fill").font(.largeTitle).foregroundStyle(.secondary)
                            if !isUnlocked { Button("잠금 해제") { Task { await unlock() } }.buttonStyle(.borderedProminent) }
                        }
                    }
                }
            }
            .onChange(of: phase, initial: true) { _, now in
                if now == .background { isUnlocked = false }
                if now == .active && isEnabled && !isUnlocked { Task { await unlock() } }
            }
            .onChange(of: isEnabled) { _, on in if on { isUnlocked = true } } // 방금 켠 사람은 이미 본인 확인을 했습니다.
    }

    private func unlock() async { isUnlocked = await Biometrics.confirm("내 갤러리를 엽니다.") }
}

enum Biometrics {
    /// Face ID가 안 되면 아이폰 암호로 확인합니다.
    static func confirm(_ reason: String) async -> Bool {
        (try? await LAContext().evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason)) ?? false
    }
}

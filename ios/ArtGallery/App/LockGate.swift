// Face ID 잠금. 켜 두면 앱을 다시 열 때마다 본인 확인을 하고, 앱 전환 화면에서도 내용을 가립니다.
import LocalAuthentication
import SwiftUI

struct LockGate<Content: View>: View {
    @AppStorage(SettingKey.appLock) private var isEnabled = false
    @Environment(\.scenePhase) private var phase
    @State private var isUnlocked = false
    @State private var hasAsked = false // 취소했을 때 확인 창이 끝없이 다시 뜨지 않게 합니다.
    @State private var cover = CoverWindow()
    @ViewBuilder let content: Content

    private var isCovered: Bool { isEnabled && (!isUnlocked || phase != .active) }

    var body: some View {
        content
            .overlay { if isCovered { coverView } }
            .onChange(of: phase, initial: true) { _, now in
                if now == .background { isUnlocked = false; hasAsked = false }
                if now == .active && isEnabled && !isUnlocked && !hasAsked { unlock() }
                updateCover()
            }
            .onChange(of: isUnlocked) { updateCover() }
            .onChange(of: isEnabled) { _, on in
                if on { isUnlocked = true } // 방금 켠 사람은 이미 본인 확인을 했습니다.
                updateCover()
            }
    }

    private var coverView: some View {
        ZStack {
            Rectangle().fill(.background).ignoresSafeArea()
            VStack(spacing: 16) {
                Image(systemName: "lock.fill").font(.largeTitle).foregroundStyle(.secondary)
                if !isUnlocked { Button("잠금 해제", action: unlock).buttonStyle(.borderedProminent) }
            }
        }
        .tint(Theme.accent)
    }

    private func updateCover() { if isCovered { cover.show(coverView) } else { cover.hide() } }

    private func unlock() {
        hasAsked = true
        Task { isUnlocked = await Biometrics.confirm("내 갤러리를 엽니다.", allowWithoutPasscode: true) }
    }
}

/// 열려 있는 창(사진 크게 보기 등)까지 덮도록 맨 위에 별도의 창을 띄웁니다.
@MainActor
private final class CoverWindow {
    private var window: UIWindow?

    func show(_ view: some View) {
        guard let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first else { return }
        let window = window ?? UIWindow(windowScene: scene)
        window.windowLevel = .alert + 1
        window.rootViewController = UIHostingController(rootView: view)
        window.isHidden = false
        self.window = window
    }
    func hide() {
        window?.isHidden = true
        window = nil
    }
}

enum Biometrics {
    /// Face ID가 안 되면 아이폰 암호로 확인합니다.
    /// - Parameter allowWithoutPasscode: 잠금을 켠 뒤 아이폰 암호를 없앤 경우, 기록에 영영 못 들어가는 일을 막습니다.
    static func confirm(_ reason: String, allowWithoutPasscode: Bool = false) async -> Bool {
        do {
            return try await LAContext().evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason)
        } catch let error as LAError where error.code == .passcodeNotSet {
            return allowWithoutPasscode
        } catch {
            return false
        }
    }
}

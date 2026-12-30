import SwiftData
import SwiftUI

@main
struct ArtGalleryApp: App {
    private let container: ModelContainer
    @State private var library = PhotoLibrary()
    @State private var scanner: LibraryScanner
    @State private var writer = ArtworkWriter()
    @Environment(\.scenePhase) private var phase

    init() {
        ServiceKey.clearAfterReinstall(hasRecords: Storage.hasRecords)
        do {
            container = try Storage.makeContainer(inMemory: DemoData.isRequested)
        } catch {
            fatalError("저장소를 열지 못했습니다: \(error)")
        }
        URLCache.shared.removeAllCachedResponses() // 이전 버전이 남긴 통신 흔적
        Task.detached(priority: .utility) { DataProtection.applyToAll() }
        _scanner = State(initialValue: LibraryScanner(container: container))
        DemoData.fillIfRequested(container)
    }

    var body: some Scene {
        WindowGroup {
            LockGate { RootView() }
                .environment(library)
                .environment(scanner)
                .environment(writer)
                .tint(Theme.accent)
        }
        .modelContainer(container)
        .onChange(of: phase) { _, now in if now == .background { DataProtection.applyToAll() } }
    }
}

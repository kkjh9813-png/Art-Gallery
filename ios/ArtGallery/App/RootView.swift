// 아래쪽 메뉴와, 앱이 켜질 때마다 하는 일(새 사진 분석, 끊긴 사진 다시 연결)
import SwiftData
import SwiftUI

enum AppTab: String { case library, visits, discover, map, settings }

struct RootView: View {
    @Environment(PhotoLibrary.self) private var library
    @Environment(LibraryScanner.self) private var scanner
    @Environment(\.modelContext) private var context
    @Environment(\.scenePhase) private var phase
    @AppStorage(SettingKey.autoScan) private var autoScan = true
    @State private var tab = DemoData.startTab

    var body: some View {
        TabView(selection: $tab) {
            LibraryView(openDiscover: { tab = .discover }).tabItem { Label("작품", systemImage: "photo.artframe") }.tag(AppTab.library)
            VisitsView().tabItem { Label("방문", systemImage: "building.columns") }.tag(AppTab.visits)
            DiscoverView().tabItem { Label("추가", systemImage: "plus") }.badge(scanner.suggestions.count).tag(AppTab.discover)
            MapScreen().tabItem { Label("지도", systemImage: "map") }.tag(AppTab.map)
            SettingsView().tabItem { Label("설정", systemImage: "gearshape") }.tag(AppTab.settings)
        }
        .task(id: phase) {
            guard phase == .active else { return }
            library.refresh()
            await update()
        }
        .onChange(of: library.revision) { Task { await update() } }
    }

    private func update() async {
        guard library.canRead else { return }
        let container = context.container
        _ = try? await Task.detached(priority: .utility) { try await PhotoRelinker(modelContainer: container).run() }.value
        if autoScan { scanner.start() } else { await scanner.refreshSuggestions() }
    }
}

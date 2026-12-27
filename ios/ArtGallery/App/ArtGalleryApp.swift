import SwiftData
import SwiftUI

@main
struct ArtGalleryApp: App {
    private let container: ModelContainer
    @State private var library = PhotoLibrary()
    @State private var scanner: LibraryScanner
    @State private var writer = ArtworkWriter()

    init() {
        do {
            container = try Storage.makeContainer(inMemory: DemoData.isRequested)
        } catch {
            fatalError("저장소를 열지 못했습니다: \(error)")
        }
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
    }
}

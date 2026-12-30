// 설정: 사진 접근, 자동 찾기, 잠금, 원본 연결 확인, 전체 삭제
import Photos
import SwiftData
import SwiftUI

struct SettingsView: View {
    @Environment(PhotoLibrary.self) private var library
    @Environment(LibraryScanner.self) private var scanner
    @Environment(ArtworkWriter.self) private var writer
    @Environment(\.modelContext) private var context
    @Environment(\.openURL) private var openURL
    @AppStorage(SettingKey.autoScan) private var autoScan = true
    @AppStorage(SettingKey.appLock) private var appLock = false
    @AppStorage(SettingKey.lookUp) private var lookUp = true
    @AppStorage(SettingKey.showExhibition) private var showExhibition = true
    @State private var linkResult: String?
    @State private var isChecking = false
    @State private var isDeleting = false
    @State private var catalogSize: Int64 = 0

    private var access: String {
        switch library.status {
        case .authorized: "모든 사진"
        case .limited: "선택한 사진만"
        case .notDetermined: "아직 묻지 않음"
        default: "꺼짐"
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    LabeledContent("사진 접근", value: access)
                    if library.isLimited { Button("허용한 사진 바꾸기") { library.manageSelection() } }
                    Button("설정 앱에서 권한 바꾸기") { if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) } }
                    Toggle("앱을 열 때 새 사진 찾기", isOn: $autoScan)
                    Button("넘긴 제안 다시 보기") { Task { await scanner.restoreDismissed() } }
                } header: { Text("사진") } footer: { Text("새 사진과 바뀐 사진만 분석합니다.") }

                Section {
                    Button("원본 연결 확인") { Task { await checkLinks() } }.disabled(isChecking || !library.canRead)
                    if let linkResult { Text(linkResult).foregroundStyle(.secondary) }
                } footer: { Text("아이폰을 바꾸거나 백업에서 복원한 뒤 원본이 열리지 않으면 눌러 주세요.") }

                Section {
                    Toggle("작품 정보 자동으로 찾기", isOn: $lookUp)
                } footer: { Text("위키데이터·위키백과·위키미디어 공용에서 작품 목록과 작은 그림을 받아, 내 사진과 이 아이폰 안에서 비교합니다. 미술관마다 처음 한 번 10~30MB쯤 받고, 「작품 찾기」에서 닮은 그림이 없거나 「더 넓게 찾아보기」를 누르면 더 받습니다. 내 사진은 보내지 않습니다.") }

                Section {
                    LabeledContent("받아 둔 미술관 자료", value: catalogSize.formatted(.byteCount(style: .file)))
                    Button("받아 둔 자료 지우기") { Task { await ArtworkCatalog.shared.clear(); catalogSize = await ArtworkCatalog.shared.size() } }.disabled(catalogSize == 0)
                } footer: { Text("작품을 비교하려고 받은 목록과 그림 특징입니다. 지워도 저장한 작품은 그대로이고, 필요하면 다시 받습니다. 앱을 삭제하면 이 자료와 앱에 저장한 작품 기록이 모두 함께 지워집니다. 사진 보관함의 원본은 남습니다.") }
                .task { catalogSize = await ArtworkCatalog.shared.size() }

                ServiceKeySection()
                Section { Toggle("사진 위에 전시회 이름 표시", isOn: $showExhibition) }

                Section {
                    Toggle("Face ID로 잠그기", isOn: Binding(get: { appLock }, set: { value in
                        Task { if await Biometrics.confirm(value ? "잠금을 켭니다." : "잠금을 끕니다.") { appLock = value } }
                    }))
                } footer: { Text("앱을 열 때마다 본인 확인을 합니다.") }

                Section("개인정보") {
                    Text("사진과 기록은 이 아이폰에만 저장됩니다. 사진 분석과 AI 설명도 이 아이폰 안에서 처리합니다. 밖으로 나가는 것은 세 가지입니다. 지도를 보거나 장소를 찾을 때 보고 있는 지역과 검색어가 Apple에 전달되고, 「근처 미술관 찾기」를 누르면 사진을 찍은 위치도 전달됩니다. 작품 정보를 찾을 때는 앱에 든 미술관의 위치와 작품 제목·작가·번호, 직접 적은 검색어가 위키백과·위키데이터에 전달됩니다. 전시회를 찾을 때는 앱에 든 미술관의 위치·이름과 찍은 날짜가 위키데이터에, 한국이면 내 인증키와 함께 문화포털(공공데이터포털)에 전달됩니다. 직접 등록한 장소의 위치는 보내지 않습니다.")
                        .font(.footnote)
                }
                Section { Button("모든 기록 삭제", role: .destructive) { isDeleting = true } }
            }
            .defaultScrollAnchor(DemoData.isRequested ? .center : nil) // 개발 중 화면 캡처용
            .navigationTitle("설정")
            .confirmationDialog("모든 기록을 지울까요?", isPresented: $isDeleting, titleVisibility: .visible) {
                Button("모두 삭제", role: .destructive, action: deleteAll)
            } message: { Text("작품 정보, 메모, 방문 기록이 지워지고 되돌릴 수 없습니다. 사진 보관함의 원본은 그대로 남습니다.") }
        }
    }

    private func checkLinks() async {
        isChecking = true
        defer { isChecking = false }
        let container = context.container
        guard let result = try? await Task.detached(operation: { try await PhotoRelinker(modelContainer: container).run() }).value else {
            linkResult = "확인하지 못했어요. 다시 시도해 주세요."
            return
        }
        linkResult = result.missing == 0 ? "모든 원본이 연결되어 있어요. (새로 연결 \(result.relinked)장)"
            : "새로 연결 \(result.relinked)장, 찾지 못함 \(result.missing)장. 찾지 못한 사진은 저장해 둔 미리보기로 보여 드립니다."
    }

    private func deleteAll() {
        writer.reset()
        Task {
            await scanner.halt() // 분석하던 기록을 지우면 안 되므로 먼저 멈춥니다.
            eraseRecords()
            await ArtworkCatalog.shared.clear() // 다녀온 미술관이 드러나는 임시 파일
            catalogSize = 0
            await scanner.refreshSuggestions()
        }
    }

    private func eraseRecords() {
        for artwork in (try? context.fetch(FetchDescriptor<Artwork>())) ?? [] { context.delete(artwork) }
        for place in (try? context.fetch(FetchDescriptor<Place>())) ?? [] { context.delete(place) }
        for record in (try? context.fetch(FetchDescriptor<ScanRecord>())) ?? [] { context.delete(record) }
        try? context.save()
    }
}

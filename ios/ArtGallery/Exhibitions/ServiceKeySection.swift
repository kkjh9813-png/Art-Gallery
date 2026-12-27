// 설정 화면의 "한국 전시회 찾기" 칸: 인증키 넣기, 확인, 지우기
import SwiftUI

struct ServiceKeySection: View {
    @State private var hasKey = ServiceKey.load() != nil
    @State private var text = ""
    @State private var result: String?
    @State private var isChecking = false

    var body: some View {
        Section {
            if hasKey {
                LabeledContent("인증키", value: "저장됨")
                Button("인증키 확인") { Task { await check() } }.disabled(isChecking)
                Button("인증키 지우기", role: .destructive) { hasKey = !ServiceKey.save(""); result = nil }.disabled(isChecking)
            } else {
                SecureField("인증키 붙여 넣기", text: $text).textInputAutocapitalization(.never).autocorrectionDisabled()
                Button("저장하고 확인", action: save).disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                Link("인증키 신청 페이지 열기", destination: URL(string: "https://www.data.go.kr/data/15138937/openapi.do")!)
            }
            if isChecking { ProgressView() }
            if let result { Text(result).foregroundStyle(.secondary) }
        } header: { Text("한국 전시회 찾기") } footer: {
            Text("공공데이터포털에서 「한눈에보는문화정보조회서비스」를 활용신청하면 받는 무료 인증키입니다. 이 아이폰의 키체인에만 보관하고, 문화포털에 물을 때만 씁니다. 다른 나라 전시회는 인증키 없이 위키데이터에서 찾습니다.")
        }
    }

    private func save() {
        guard ServiceKey.save(text) else { result = "인증키를 저장하지 못했어요."; return }
        text = ""
        hasKey = true
        Task { await check() }
    }

    private func check() async {
        isChecking = true
        defer { isChecking = false }
        do {
            result = switch try await ExhibitionFinder().checkKey() {
            case .past(let title): "인증키가 작동해요. 끝난 전시회도 찾을 수 있어요. (예: \(title))"
            case .currentOnly: "인증키는 작동하지만, 끝난 전시회는 나오지 않았어요. 지금 열리는 전시회만 찾을 수 있어요."
            case .empty: "연결은 됐지만 전시회가 하나도 나오지 않았어요."
            }
        } catch { result = ExhibitionFinder.explain(error) }
    }
}

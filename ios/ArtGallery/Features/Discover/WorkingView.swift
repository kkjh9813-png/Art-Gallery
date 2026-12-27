// 기다리는 동안 보여 주는 화면
import SwiftUI

/// 기다리는 동안 보여 주는 화면. 글이 한 줄로 가운데에 자연스럽게 나옵니다.
struct WorkingView: View {
    let text: String
    let done: Int
    let total: Int
    var body: some View {
        VStack(spacing: 18) {
            Image(systemName: "photo.artframe").font(.system(size: 44)).foregroundStyle(Theme.accent).symbolEffect(.pulse)
            Text(text).font(.headline).multilineTextAlignment(.center).contentTransition(.opacity)
            if total > 1 {
                ProgressView(value: Double(done), total: Double(total)).frame(maxWidth: 220)
                Text("\(min(done + 1, total)) / \(total)").font(.subheadline).foregroundStyle(.secondary).monospacedDigit()
            } else {
                ProgressView()
            }
        }
        .padding(32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .animation(.easeInOut, value: text)
    }
}

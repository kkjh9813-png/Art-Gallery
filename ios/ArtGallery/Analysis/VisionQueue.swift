// 이미지 분석을 한 줄로 세워 한 번에 하나씩 합니다.
// Vision은 답이 나올 때까지 스레드를 붙잡습니다. 여러 개를 한꺼번에 돌리면 앱의 다른 일까지 서로 기다리다 멈출 수 있습니다.
import Foundation

enum VisionQueue {
    private static let queue = DispatchQueue(label: "ArtGallery.vision", qos: .userInitiated)

    static func run<T: Sendable>(_ work: @escaping @Sendable () throws -> T) async throws -> T {
        try await withCheckedThrowingContinuation { waiting in
            queue.async { waiting.resume(with: Result { try autoreleasepool(invoking: work) }) }
        }
    }
}

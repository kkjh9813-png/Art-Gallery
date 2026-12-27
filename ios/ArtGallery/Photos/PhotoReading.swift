// 사진이 작품인지 명판인지 구분하고, 명판의 글을 읽습니다.
import Foundation
import GalleryCore
import UIKit

extension PhotoImport {
    /// 사진 종류를 정합니다. 명판인지 보고, 앞 작품과 거의 같으면 추가 컷으로 봅니다.
    static func classify(_ drafts: [DraftPhoto]) async -> [PhotoKind] {
        await Task.detached(priority: .userInitiated) {
            var previous: (image: CGImage, date: Date?)?
            return drafts.map { draft in
                guard let image = UIImage(data: draft.preview)?.cgImage else { return draft.kind }
                if let signals = try? VisionAnalyzer.signals(of: image), PhotoClassifier.kind(for: signals) == .label { return .label }
                if let previous, let now = draft.takenAt, let before = previous.date,
                   let distance = try? VisionAnalyzer.distance(previous.image, image),
                   PhotoClassifier.isDetail(distance: distance, seconds: now.timeIntervalSince(before)) { return .detail }
                previous = (image, draft.takenAt)
                return .art
            }
        }.value
    }

    static func readLabel(_ preview: Data) async -> String {
        await Task.detached(priority: .userInitiated) {
            guard let image = UIImage(data: preview)?.cgImage else { return "" }
            return (try? VisionAnalyzer.readText(in: image)) ?? ""
        }.value
    }

    /// 작품 옆에 작게 찍힌 명판까지 읽을 수 있도록 원본에 가까운 크기로 봅니다.
    static func readText(_ photo: DraftPhoto) async -> String {
        if let asset = AssetLoader.asset(photo.assetID), let image = await AssetLoader.image(for: asset, maxPixels: 3500, network: true)?.cgImage {
            return await Task.detached(priority: .userInitiated) { (try? VisionAnalyzer.readText(in: image)) ?? "" }.value
        }
        return await readLabel(photo.preview)
    }
}

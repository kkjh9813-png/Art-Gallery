// 그림이 화면의 일부만 차지하거나, 잘린 채 벽·옆 그림과 함께 찍힌 사진에서 후보 여덟 가운데 정답이 드는지(맥에서만).
// 가까운 여덟을 그대로 보여 줄 때와, 넷은 그대로 두고 넷은 가운데를 좁혀 보아 더할 때를 견줍니다.
import CoreImage
import Foundation

@main enum EvaluateFocus {
    /// 한 변이 part 배인 곳만 화면 가운데쯤에 놓고, 둘레는 벽과 다른 그림으로 채웁니다.
    static func scene(_ art: CGImage, beside other: CGImage, _ part: Double, _ random: inout Gallery.SystemSeed) -> CGImage? {
        func r(_ a: Double, _ b: Double) -> Double { Double.random(in: a...b, using: &random) }
        let w = Double(art.width) * part, h = Double(art.height) * part, W = 1280.0, H = 960.0
        guard let cut = art.cropping(to: CGRect(x: r(0, Double(art.width) - w), y: r(0, Double(art.height) - h), width: w, height: h)) else { return nil }
        func put(_ image: CGImage, _ size: Double, _ x: Double, _ y: Double) -> CIImage {
            let scale = min(W * size / Double(image.width), H * size / Double(image.height)), wide = Double(image.width) * scale, high = Double(image.height) * scale
            return CIImage(cgImage: image).transformed(by: CGAffineTransform(translationX: x * W - wide / 2, y: y * H - high / 2).scaledBy(x: scale, y: scale))
        }
        let grey = r(0.4, 0.9), wall = CIImage(color: CIColor(red: grey, green: grey * r(0.88, 1), blue: grey * r(0.8, 1)))
        let image = put(cut, r(0.5, 0.75), r(0.42, 0.58), r(0.42, 0.58)).composited(over: put(other, 0.5, Bool.random(using: &random) ? 0 : 1, r(0.3, 0.7))).composited(over: wall)
            .applyingFilter("CIColorControls", parameters: ["inputBrightness": r(-0.1, 0.08), "inputContrast": r(0.85, 1.1), "inputSaturation": r(0.75, 1.15)])
            .applyingFilter("CIGaussianBlur", parameters: ["inputRadius": r(0, 1.2)])
        return Gallery.context.createCGImage(image, from: CGRect(x: 0, y: 0, width: W, height: H))
    }

    static func main() async throws {
        let ids = try JSONDecoder().decode([String].self, from: Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[1]))).prefix(150)
        var data: [String: Data] = [:]
        await withTaskGroup(of: (String, Data?).self) { group in
            var rest = ids[...]
            func add() { if let id = rest.popFirst() { group.addTask { (id, try? await URLSession.shared.data(from: URL(string: "https://storage.googleapis.com/gcs-public-data--met/\(id)/0.jpg")!).0) } } }
            for _ in 0..<16 { add() }
            for await (id, bytes) in group { if let bytes { data[id] = bytes.count > 1000 ? bytes : nil }; add() }
        }
        var random = Gallery.SystemSeed(), works: [ArtworkMatcher.Work] = [], big: [CGImage] = []
        for id in ids {
            guard let bytes = data[id], let small = Gallery.load(bytes, 330), let large = Gallery.load(bytes, 1600), let work = try ArtworkMatcher.work(of: small, describe: { try ArtworkMatcher.vector(of: $0) }) else { continue }
            works.append(work); big.append(large)
        }
        print("그림 \(works.count)점")
        func rank(_ queries: [ArtworkMatcher.Vector]) -> [(id: Int, distance: Float)] { works.indices.map { ($0, ArtworkMatcher.compare(queries, to: works[$0]).distance) }.sorted { $0.1 < $1.1 } }
        for part in [1.0, 0.6, 0.4] {
            var top1 = 0, top4 = 0, top8 = 0, mixed = 0, n = 0
            for (i, art) in big.enumerated() {
                guard let photo = scene(art, beside: big[(i + 7) % big.count], part, &random) else { continue }
                let first = rank(ArtworkMatcher.queryVectors(of: photo)).prefix(8).filter { $0.distance < 1 }, focus = rank(ArtworkMatcher.focusVectors(of: photo)).prefix(8).filter { $0.distance < 1 }
                let head = first.prefix(4).filter { $0.distance < 0.9 }.map(\.id), extra = focus.map(\.id).filter { !head.contains($0) }.prefix(4)
                let shown = (head + extra + first.dropFirst(head.count).map(\.id).filter { !extra.contains($0) }).prefix(8)
                n += 1
                if first.first?.id == i { top1 += 1 }
                if first.prefix(4).contains(where: { $0.id == i }) { top4 += 1 }
                if first.contains(where: { $0.id == i }) { top8 += 1 }
                if shown.contains(i) { mixed += 1 }
            }
            func share(_ count: Int) -> String { String(format: "%.1f%%", Double(count) / Double(max(n, 1)) * 100) }
            print("[그림의 한 변 \(Int(part * 100))%] 첫 번째 \(share(top1))  넷 안에 \(share(top4))  여덟 안에 \(share(top8))  넷+좁혀 본 넷 \(share(mixed))")
        }
    }
}

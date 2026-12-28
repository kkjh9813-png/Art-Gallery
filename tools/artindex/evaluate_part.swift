// 그림의 일부만 찍은 사진으로 어떤 작품인지 찾는 정확도 시험(맥에서만). 조각을 함께 비교했을 때와 아닐 때를 견줍니다.
import CoreImage
import Foundation

@main enum EvaluatePart {
    /// 그림에서 한 변이 part 배인 곳을 찍은 것처럼 잘라 살짝 기울이고 색을 바꿉니다.
    static func closeUp(_ art: CGImage, _ part: Double, _ random: inout Gallery.SystemSeed) -> CGImage? {
        func r(_ a: Double, _ b: Double) -> Double { Double.random(in: a...b, using: &random) }
        let w = Double(art.width) * min(1, part * r(0.85, 1.15)), h = Double(art.height) * min(1, part * r(0.85, 1.15))
        guard let cut = art.cropping(to: CGRect(x: r(0, Double(art.width) - w), y: r(0, Double(art.height) - h), width: w, height: h)) else { return nil }
        let turned = CIImage(cgImage: cut).clampedToExtent().transformed(by: CGAffineTransform(rotationAngle: r(-0.06, 0.06)))
            .applyingFilter("CIColorControls", parameters: ["inputBrightness": r(-0.1, 0.08), "inputContrast": r(0.85, 1.1), "inputSaturation": r(0.75, 1.15)])
            .applyingFilter("CITemperatureAndTint", parameters: ["inputNeutral": CIVector(x: r(5000, 7400), y: 0), "inputTargetNeutral": CIVector(x: 6500, y: 0)])
            .applyingFilter("CIGaussianBlur", parameters: ["inputRadius": r(0, 1.2)])
        return Gallery.context.createCGImage(turned, from: CGRect(x: 0, y: 0, width: cut.width, height: cut.height))
    }

    static func main() async throws {
        let ids = try JSONDecoder().decode([String].self, from: Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[1]))).prefix(200)
        let pixels = CommandLine.arguments.count > 2 ? Int(CommandLine.arguments[2])! : 330 // 도감 그림의 크기
        var data: [String: Data] = [:]
        await withTaskGroup(of: (String, Data?).self) { group in
            var rest = ids[...]
            func add() { if let id = rest.popFirst() { group.addTask { (id, try? await URLSession.shared.data(from: URL(string: "https://storage.googleapis.com/gcs-public-data--met/\(id)/0.jpg")!).0) } } }
            for _ in 0..<16 { add() }
            for await (id, bytes) in group { if let bytes { data[id] = bytes.count > 1000 ? bytes : nil }; add() }
        }
        var random = Gallery.SystemSeed(), whole: [ArtworkMatcher.Vector] = [], tiles: [[ArtworkMatcher.Vector]] = [], small3: [[ArtworkMatcher.Vector]] = [], big: [CGImage] = []
        let began = Date()
        for id in ids {
            guard let bytes = data[id], let small = Gallery.load(bytes, pixels), let large = Gallery.load(bytes, 1600), let vector = try ArtworkMatcher.vector(of: small) else { continue }
            whole.append(vector); big.append(large)
            tiles.append(try ArtworkMatcher.grid(of: small, size: 0.5, count: 3).compactMap { try ArtworkMatcher.vector(of: $0) })
            small3.append(try ArtworkMatcher.grid(of: small, size: 1 / 3, count: 4).compactMap { try ArtworkMatcher.vector(of: $0) })
        }
        print("그림 \(whole.count)점, 특징 한 번에 \(Date().timeIntervalSince(began) / Double(whole.count * 26) * 1000)ms")
        func q(_ v: [Float]) -> String { let s = v.sorted(); return [0.02, 0.05, 0.25, 0.5, 0.75, 0.95].map { String(format: "%.3f", s[Int(Double(s.count - 1) * $0)]) }.joined(separator: " ") }
        // 전시장 사진(전체)도 넣어, 조각 때문에 원래 잘 찾던 것이 나빠지지 않는지 봅니다.
        for part in [0.7, 0.5, 0.35, 0.25, 0] {
            let queries: [[ArtworkMatcher.Vector]] = big.map { art in
                if part == 0 { return Gallery.gallery(art, &random).map { ArtworkMatcher.queryVectors(of: $0) } ?? [] }
                return closeUp(art, part, &random).flatMap { try? ArtworkMatcher.vector(of: $0) }.map { [$0] } ?? []
            }
            for (name, level) in [("전체만", 0), ("절반 조각", 1), ("3분의 1 조각까지", 2)] {
                var top1 = 0, top4 = 0, n = 0, known: [(Float, Float, Bool)] = [], unknown: [(Float, Float)] = []
                for (i, query) in queries.enumerated() where !query.isEmpty {
                    n += 1
                    let all = whole.indices.map { j in (j, ([whole[j]] + (level > 0 ? tiles[j] : []) + (level > 1 ? small3[j] : [])).map { ArtworkMatcher.distance(query, to: $0) }.min()!) }.sorted { $0.1 < $1.1 }
                    if all[0].0 == i { top1 += 1 }
                    if all.prefix(4).contains(where: { $0.0 == i }) { top4 += 1 }
                    known.append((all[0].1, all[1].1 - all[0].1, all[0].0 == i))
                    let others = all.filter { $0.0 != i }
                    unknown.append((others[0].1, others[1].1 - others[0].1))
                }
                print(String(format: "[%@ · %@] 첫 번째 %.1f%%  넷 안에 %.1f%%", part == 0 ? "전시장 사진" : "한 변 \(Int(part * 100))%", name, Float(top1) / Float(n) * 100, Float(top4) / Float(n) * 100))
                print("   맞힌 거리", q(known.filter(\.2).map(\.0)), "/ 없는 작품 거리", q(unknown.map(\.0)))
                for limit in [Float(0.6), 0.65, 0.7, 0.75, 0.8, 0.85] { for gap in [Float(0.05), 0.1, 0.15] {
                    let yes = known.filter { $0.0 < limit && $0.1 >= gap }, wrong = yes.filter { !$0.2 }.count
                    let fake = unknown.filter { $0.0 < limit && $0.1 >= gap }.count
                    print(String(format: "   거리<%.2f 차이>=%.2f 맞게 채움 %.1f%% 틀리게 채움 %.1f%% 없는 작품을 채움 %.1f%%", limit, gap, Float(yes.count - wrong) / Float(n) * 100, Float(wrong) / Float(n) * 100, Float(fake) / Float(n) * 100))
                } }
            }
        }
    }
}

// 작품 찾기 정확도 시험(맥에서만). 메트로폴리탄 미술관 공개 그림을 전시장 사진처럼 바꿔 넣고 얼마나 맞히는지 잽니다.
import CoreImage
import CoreImage.CIFilterBuiltins
import Foundation
import ImageIO

@main enum Evaluate {
    static let context = CIContext()

    static func load(_ data: Data, _ pixels: Int) -> CGImage? {
        CGImageSourceCreateWithData(data as CFData, nil).flatMap {
            CGImageSourceCreateThumbnailAtIndex($0, 0, [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceThumbnailMaxPixelSize: pixels] as CFDictionary)
        }
    }

    /// 벽, 금빛 액자, 비스듬한 각도, 조명색, 흐림, 앞사람까지 흉내 냅니다.
    static func gallery(_ art: CGImage, _ random: inout SystemSeed) -> CGImage? {
        func r(_ a: Double, _ b: Double) -> Double { Double.random(in: a...b, using: &random) }
        let w = Double(art.width), h = Double(art.height), border = r(0.02, 0.12) * min(w, h)
        let gold = CIImage(color: CIColor(red: r(0.3, 0.7), green: r(0.2, 0.5), blue: 0.15)).cropped(to: CGRect(x: -border, y: -border, width: w + 2 * border, height: h + 2 * border))
        var image = CIImage(cgImage: art).composited(over: gold)
        let W = 1280.0, H = 960.0, fit = min(W / (w + 2 * border), H / (h + 2 * border)) * r(0.5, 0.95)
        let fw = (w + 2 * border) * fit, fh = (h + 2 * border) * fit
        let x = (W - fw) * r(0.2, 0.8), y = (H - fh) * r(0.2, 0.8), slant = r(-0.13, 0.13), keystone = r(-0.06, 0.06)
        func v(_ px: Double, _ py: Double) -> CIVector { CIVector(x: px, y: py) }
        image = image.applyingFilter("CIPerspectiveTransform", parameters: [
            "inputBottomLeft": v(x - keystone * fw, y + max(0, slant) * fh), "inputTopLeft": v(x + keystone * fw, y + fh - max(0, slant) * fh),
            "inputBottomRight": v(x + fw + keystone * fw, y + max(0, -slant) * fh), "inputTopRight": v(x + fw - keystone * fw, y + fh - max(0, -slant) * fh),
        ])
        let grey = r(0.35, 0.95)
        image = image.composited(over: CIImage(color: CIColor(red: grey, green: grey * r(0.85, 1), blue: grey * r(0.75, 1))))
        if r(0, 1) < 0.3 {
            let head = CIFilter.radialGradient()
            head.center = CGPoint(x: r(200, 1080), y: r(-60, 80)); head.radius0 = 110; head.radius1 = 125
            head.color0 = CIColor(red: 0.08, green: 0.07, blue: 0.07); head.color1 = CIColor(red: 0, green: 0, blue: 0, alpha: 0)
            image = head.outputImage!.composited(over: image)
        }
        image = image.applyingFilter("CIColorControls", parameters: ["inputBrightness": r(-0.12, 0.08), "inputContrast": r(0.8, 1.1), "inputSaturation": r(0.7, 1.15)])
            .applyingFilter("CITemperatureAndTint", parameters: ["inputNeutral": v(r(4800, 7600), 0), "inputTargetNeutral": v(6500, 0)])
            .applyingFilter("CIGaussianBlur", parameters: ["inputRadius": r(0, 1.8)])
        return context.createCGImage(image, from: CGRect(x: 0, y: 0, width: W, height: H))
    }

    struct SystemSeed: RandomNumberGenerator { var s: UInt64 = 7; mutating func next() -> UInt64 { s = s &* 6364136223846793005 &+ 1442695040888963407; return s ^ (s >> 31) } }

    static func main() async throws {
        let ids = try JSONDecoder().decode([String].self, from: Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[1])))
        var data: [String: Data] = [:]
        await withTaskGroup(of: (String, Data?).self) { group in
            var rest = ids[...]
            func add() { if let id = rest.popFirst() { group.addTask { (id, try? await URLSession.shared.data(from: URL(string: "https://storage.googleapis.com/gcs-public-data--met/\(id)/0.jpg")!).0) } } }
            for _ in 0..<16 { add() }
            for await (id, bytes) in group { if let bytes { data[id] = bytes.count > 1000 ? bytes : nil }; add() }
        }
        var random = SystemSeed()
        var refs: [ArtworkMatcher.Vector] = [], plain: [ArtworkMatcher.Vector] = [], queries: [[ArtworkMatcher.Vector]] = []
        for id in ids {
            guard let bytes = data[id], let small = load(bytes, 330), let big = load(bytes, 1100), let ref = try ArtworkMatcher.vector(of: small), let photo = gallery(big, &random) else { continue }
            let q = ArtworkMatcher.queryVectors(of: photo)
            guard let first = q.first else { continue }
            refs.append(ref); plain.append(first); queries.append(q)
        }
        print("그림 \(refs.count)점, 벡터 길이 \(refs[0].count), 네모를 찾은 사진 \(queries.filter { $0.count > 1 }.count)장")
        for (name, set) in [("그대로", plain.map { [$0] }), ("액자 펴기 포함", queries)] {
            var top1 = 0, top5 = 0, known: [(Float, Float, Bool)] = [], unknown: [(Float, Float)] = []
            for (i, q) in set.enumerated() {
                let all = refs.enumerated().map { ($0.offset, ArtworkMatcher.distance(q, to: $0.element)) }.sorted { $0.1 < $1.1 }
                if all[0].0 == i { top1 += 1 }
                if all.prefix(5).contains(where: { $0.0 == i }) { top5 += 1 }
                known.append((all[0].1, all[1].1 - all[0].1, all[0].0 == i))
                let others = all.filter { $0.0 != i } // 도감에 없는 작품을 찍은 경우
                unknown.append((others[0].1, others[1].1 - others[0].1))
            }
            let n = Float(set.count)
            print("[\(name)] 첫 번째로 맞힘 \(Float(top1) / n * 100)%  다섯 안에 있음 \(Float(top5) / n * 100)%")
            func q(_ v: [Float]) -> String { let s = v.sorted(); return [0.05, 0.25, 0.5, 0.75, 0.95].map { String(format: "%.3f", s[Int(Double(s.count - 1) * $0)]) }.joined(separator: " ") }
            print("  있는 작품 거리", q(known.map(\.0)), " 차이", q(known.map(\.1)))
            print("  없는 작품 거리", q(unknown.map(\.0)), " 차이", q(unknown.map(\.1)))
            for limit in stride(from: Float(0.4), through: 1.0, by: 0.1) { for gap in [Float(0), 0.03, 0.06, 0.1, 0.15] {
                let yes = known.filter { $0.0 < limit && $0.1 >= gap }
                let wrong = yes.filter { !$0.2 }.count, fake = unknown.filter { $0.0 < limit && $0.1 >= gap }.count
                print(String(format: "  거리<%.1f 차이>=%.2f  자동으로 채움 %.1f%%  그중 틀림 %.1f%%  없는 작품을 잘못 채움 %.1f%%", limit, gap, Float(yes.count - wrong) / n * 100, Float(wrong) / n * 100, Float(fake) / n * 100))
            } }
        }
    }
}

// 전시물 사진과 일상 사진을 Apple Vision이 어떻게 보는지 잽니다(맥에서만). 결과로 앱의 전시물 구분 기준을 만듭니다.
// 사진은 위키미디어 공용과 메트로폴리탄 미술관의 공개 사진이며 저장하지 않습니다.
import CoreImage
import CryptoKit
import Foundation
import Vision

@main enum Measure {
    static func thumbnail(_ file: String) -> URL? {
        let name = file.replacingOccurrences(of: " ", with: "_")
        let hash = Insecure.MD5.hash(data: Data(name.utf8)).map { String(format: "%02x", $0) }.joined()
        guard let safe = name.addingPercentEncoding(withAllowedCharacters: .alphanumerics.union(CharacterSet(charactersIn: "-_.~"))) else { return nil }
        return URL(string: "https://upload.wikimedia.org/wikipedia/commons/thumb/\(hash.prefix(1))/\(hash.prefix(2))/\(safe)/960px-\(safe)")
    }

    static func get(_ url: URL) async -> Data? {
        var request = URLRequest(url: url, timeoutInterval: 40)
        request.setValue("ArtGallery-iOS/1.0", forHTTPHeaderField: "User-Agent")
        for _ in 0..<4 {
            guard let (data, response) = try? await URLSession.shared.data(for: request), let code = (response as? HTTPURLResponse)?.statusCode else { continue }
            if code == 200 { return data }
            guard code == 429 || code == 503 else { return nil }
            try? await Task.sleep(for: .seconds(6))
        }
        return nil
    }

    /// 사람만 오려 전시장 사진 앞에 세웁니다(작품 앞에서 찍은 인물 사진).
    static func posing(_ person: CGImage, in room: CGImage, _ random: inout Gallery.SystemSeed) throws -> CGImage? {
        let cut = VNGeneratePersonSegmentationRequest()
        cut.qualityLevel = .balanced
        try VNImageRequestHandler(cgImage: person).perform([cut])
        guard let mask = cut.results?.first?.pixelBuffer else { return nil }
        let photo = CIImage(cgImage: person), flat = CIImage(cvPixelBuffer: mask), back = CIImage(cgImage: room)
        let fitted = flat.transformed(by: CGAffineTransform(scaleX: photo.extent.width / flat.extent.width, y: photo.extent.height / flat.extent.height))
        let alone = photo.applyingFilter("CIBlendWithMask", parameters: ["inputBackgroundImage": CIImage(color: .clear).cropped(to: photo.extent), "inputMaskImage": fitted])
        let scale = back.extent.height * Double.random(in: 0.55...0.95, using: &random) / photo.extent.height, width = photo.extent.width * scale
        let x = back.extent.width * Double.random(in: 0.3...0.7, using: &random) - width / 2
        let all = alone.transformed(by: CGAffineTransform(scaleX: scale, y: scale).concatenating(CGAffineTransform(translationX: x, y: 0))).composited(over: back)
        return Gallery.context.createCGImage(all, from: back.extent)
    }

    static func describe(_ image: CGImage) throws -> String {
        let classify = VNClassifyImageRequest(), faces = VNDetectFaceRectanglesRequest(), people = VNDetectHumanRectanglesRequest(), text = VNDetectTextRectanglesRequest()
        try VNImageRequestHandler(cgImage: image).perform([classify, faces, people, text])
        func area(_ boxes: [VNDetectedObjectObservation]?) -> Double { (boxes ?? []).reduce(0) { $0 + Double($1.boundingBox.width * $1.boundingBox.height) } }
        let labels = (classify.results ?? []).filter { $0.confidence > 0.02 }.map { "\($0.identifier):\(String(format: "%.2f", $0.confidence))" }.joined(separator: ",")
        let vector = try ArtworkMatcher.vector(of: image) ?? []
        let bytes = Data(vector.map { UInt8(bitPattern: Int8(max(-127, min(127, $0 * 500)))) })
        return String(format: "%.3f %.3f %.3f %d", area(faces.results), area(people.results), area(text.results), text.results?.count ?? 0) + " [\(labels)] \(bytes.base64EncodedString())"
    }

    static func met(_ id: String) -> URL { URL(string: "https://storage.googleapis.com/gcs-public-data--met/\(id)/0.jpg")! }

    static func main() async throws {
        print("LABELS", try VNClassifyImageRequest().supportedIdentifiers().joined(separator: ","))
        let list = try JSONDecoder().decode([[String]].self, from: Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[1])))
        let works = try JSONDecoder().decode([String].self, from: Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[2])))
        let shard = Int(CommandLine.arguments[3])!, shards = Int(CommandLine.arguments[4])!, hung = CommandLine.arguments[5].split(separator: "-").map { Int($0)! }
        let all: [(String, String, URL)] = list.compactMap { row in thumbnail(row[2]).map { (row[0], row[1], $0) } }
            + works[hung[0]..<min(hung[1], works.count)].map { ("hung", "1", met($0)) }
        let jobs = all.indices.filter { $0 % shards == shard }.map { all[$0] } // 여러 맥에 나눠 맡깁니다.
        var random = Gallery.SystemSeed(s: UInt64(7 + shard)), failed = 0
        await withTaskGroup(of: (Int, Data?).self) { group in
            var next = 0
            func add() { if next < jobs.count { let i = next; next += 1; group.addTask { (i, await get(jobs[i].2)) } } }
            for _ in 0..<6 { add() }
            for await (i, data) in group {
                add()
                guard let data, var image = Gallery.load(data, 768) else { failed += 1; continue }
                if jobs[i].0 == "hung", let photo = Gallery.gallery(image, &random) { image = photo }
                if jobs[i].0 == "posing" {
                    guard let art = await get(met(works[i % works.count])).flatMap({ Gallery.load($0, 1100) }), let room = Gallery.gallery(art, &random),
                          let photo = try? posing(image, in: room, &random) else { failed += 1; continue }
                    image = photo
                }
                if let line = try? describe(image) { print("ROW", jobs[i].0, jobs[i].1, line) } else { failed += 1 }
            }
        }
        print("DONE 실패 \(failed)")
    }
}

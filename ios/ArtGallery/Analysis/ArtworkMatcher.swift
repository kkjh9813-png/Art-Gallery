// 그림의 생김새를 숫자로 바꿔 서로 얼마나 닮았는지 잽니다(Apple Vision). 앱과 정확도 시험이 함께 씁니다.
import CoreImage
import Vision

enum ArtworkMatcher {
    typealias Vector = [Float]
    typealias Describe = @Sendable (CGImage) throws -> Vector?

    /// 도감 그림 한 장의 특징
    static func vector(of image: CGImage) throws -> Vector? {
        let request = VNGenerateImageFeaturePrintRequest()
        request.revision = VNGenerateImageFeaturePrintRequestRevision2
        #if targetEnvironment(simulator)
        if let cpu = try? request.supportedComputeStageDevices[.main]?.first(where: { if case .cpu = $0 { true } else { false } }) { request.setComputeDevice(cpu, for: .main) }
        #endif
        try VNImageRequestHandler(cgImage: image).perform([request])
        guard let print = request.results?.first, print.elementType == .float else { return nil }
        return print.data.withUnsafeBytes { Array($0.bindMemory(to: Float.self)) }
    }

    /// 전시장에서 찍은 사진의 특징. 벽과 액자를 덜어 낸 모습도 함께 봅니다.
    static func queryVectors(of image: CGImage, describe: Describe = { try vector(of: $0) }) -> [Vector] {
        ([image] + crops(of: image)).compactMap { try? describe($0) }
    }

    /// 그림을 겹치는 아홉 조각(가로세로 절반 크기)으로 나눕니다. 그림의 일부만 찍은 사진과 비교하는 데 씁니다.
    static func tiles(of image: CGImage) -> [CGImage] { grid(of: image, size: 0.5, count: 3) }

    /// 한 변이 size 배인 조각을 가로세로 count개씩 고르게 겹쳐 놓습니다.
    static func grid(of image: CGImage, size: Double, count: Int) -> [CGImage] {
        let width = Double(image.width) * size, height = Double(image.height) * size, step = Double(count - 1)
        return (0..<count * count).compactMap {
            image.cropping(to: CGRect(x: Double($0 % count) * (Double(image.width) - width) / step, y: Double($0 / count) * (Double(image.height) - height) / step, width: width, height: height).integral)
        }
    }

    /// 도감 그림 한 장: 전체의 특징 하나와 조각들의 특징
    struct Work: Sendable {
        var whole: Vector
        var parts: [Vector] = []
    }

    static func work(of image: CGImage, describe: Describe) throws -> Work? {
        guard let whole = try describe(image) else { return nil }
        return Work(whole: whole, parts: tiles(of: image).compactMap { try? describe($0) })
    }

    /// 사진과 작품이 얼마나 다른지. 조각과 더 닮았으면 그림의 일부를 찍은 사진으로 봅니다.
    static func compare(_ queries: [Vector], to work: Work) -> (distance: Float, isPart: Bool) {
        let whole = distance(queries, to: work.whole), part = work.parts.map { distance(queries, to: $0) }.min() ?? .greatestFiniteMagnitude
        return part < whole ? (part, true) : (whole, false)
    }

    static func distance(_ a: Vector, _ b: Vector) -> Float {
        guard a.count == b.count else { return .greatestFiniteMagnitude }
        var sum: Float = 0
        for i in a.indices { let d = a[i] - b[i]; sum += d * d }
        return sum.squareRoot()
    }

    static func distance(_ queries: [Vector], to reference: Vector) -> Float { queries.map { distance($0, reference) }.min() ?? .greatestFiniteMagnitude }

    /// 사진 속 네모(액자·캔버스)를 찾아 반듯하게 폅니다.
    static func crops(of image: CGImage) -> [CGImage] {
        let request = VNDetectRectanglesRequest()
        request.minimumSize = 0.25
        request.minimumAspectRatio = 0.3
        request.maximumObservations = 3
        request.minimumConfidence = 0.5
        request.quadratureTolerance = 25
        try? VNImageRequestHandler(cgImage: image).perform([request])
        let source = CIImage(cgImage: image)
        let size = source.extent.size
        func scaled(_ p: CGPoint) -> CIVector { CIVector(x: p.x * size.width, y: p.y * size.height) }
        return (request.results ?? []).compactMap { box in
            let flat = source.applyingFilter("CIPerspectiveCorrection", parameters: [
                "inputTopLeft": scaled(box.topLeft), "inputTopRight": scaled(box.topRight),
                "inputBottomLeft": scaled(box.bottomLeft), "inputBottomRight": scaled(box.bottomRight),
            ])
            return context.createCGImage(flat, from: flat.extent)
        }
    }

    private static let context = CIContext()
}

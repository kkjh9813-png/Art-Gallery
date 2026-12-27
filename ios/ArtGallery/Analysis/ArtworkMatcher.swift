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

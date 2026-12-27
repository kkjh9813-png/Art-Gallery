// 공개 그림을 전시장에서 찍은 사진처럼 꾸밉니다. 정확도 시험들이 함께 씁니다.
import CoreImage
import CoreImage.CIFilterBuiltins
import Foundation
import ImageIO

enum Gallery {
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
}

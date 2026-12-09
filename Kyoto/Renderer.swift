import CoreImage
import CoreImage.CIFilterBuiltins
import UIKit

enum Renderer {
    static let context = CIContext(options: [.cacheIntermediates: false])

    /// Both radial masks have finite support. The outer annulus illustrates shielding.
    static func proposed(_ original: CGImage, fixture: Spot, adjustment: Adjustment) throws -> CGImage {
        let input = CIImage(cgImage: original)
        let rect = input.extent
        let center = CGPoint(x: rect.width * fixture.x, y: rect.height * (1-fixture.y))
        let radius = min(rect.width, rect.height) * 0.36
        func mask(_ inner: Double, _ outer: Double, reversed: Bool = false) -> CIImage {
            let gradient = CIFilter.radialGradient()
            gradient.center = center
            gradient.radius0 = Float(inner * radius)
            gradient.radius1 = Float(outer * radius)
            gradient.color0 = reversed ? .black : .white
            gradient.color1 = reversed ? .white : .black
            return gradient.outputImage!.cropped(to: rect)
        }
        func blend(_ front: CIImage, over back: CIImage, mask: CIImage) -> CIImage {
            front.applyingFilter("CIBlendWithMask", parameters: [kCIInputBackgroundImageKey: back, kCIInputMaskImageKey: mask])
        }
        let w = adjustment.warmth
        let level = pow(2, adjustment.intensity * 1.5)
        let tinted = input.applyingFilter("CIColorMatrix", parameters: [
            "inputRVector": CIVector(x: level*(1+0.36*w), y: 0, z: 0, w: 0),
            "inputGVector": CIVector(x: 0, y: level*(1-0.12*w), z: 0, w: 0),
            "inputBVector": CIVector(x: 0, y: 0, z: level*(1-0.67*w), w: 0)])
        let shielded = tinted.applyingFilter("CIExposureAdjust", parameters: [kCIInputEVKey: -2.3 * adjustment.spill])
        let local = blend(shielded, over: tinted, mask: mask(0.12, 0.72, reversed: true))
        let result = blend(local, over: input, mask: mask(0.16, 1))
        let space = original.colorSpace.flatMap { $0.model == .rgb ? $0 : nil } ?? CGColorSpace(name: CGColorSpace.sRGB)!
        guard let image = context.createCGImage(result, from: rect, format: .RGBA8, colorSpace: space) else {
            throw FieldError("Could not render the proposal.")
        }
        return image
    }
}

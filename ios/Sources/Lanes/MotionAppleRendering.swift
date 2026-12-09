#if os(iOS)
import CoreGraphics
import QuartzCore

extension MotionColor {
    @MainActor
    private static let sRGB = CGColorSpace(name: CGColorSpace.sRGB)!

    @MainActor
    var cgColor: CGColor {
        // The sRGB space takes three components and an alpha value.
        CGColor(colorSpace: Self.sRGB, components: [CGFloat(red), CGFloat(green), CGFloat(blue), CGFloat(alpha)])!
    }

    @MainActor
    init?(cgColor: CGColor) {
        guard let components = cgColor.converted(to: Self.sRGB, intent: .defaultIntent, options: nil)?.components,
              components.count == 4, components.allSatisfy(\.isFinite) else {
            return nil
        }
        let channels = components.map { Double(min(1, max(0, $0))) }
        self.init(red: channels[0], green: channels[1], blue: channels[2], alpha: channels[3])
    }
}

extension MotionMatrix {
    var caTransform3D: CATransform3D {
        CATransform3D(
            m11: CGFloat(row1.x), m12: CGFloat(row1.y), m13: CGFloat(row1.z), m14: CGFloat(row1.w),
            m21: CGFloat(row2.x), m22: CGFloat(row2.y), m23: CGFloat(row2.z), m24: CGFloat(row2.w),
            m31: CGFloat(row3.x), m32: CGFloat(row3.y), m33: CGFloat(row3.z), m34: CGFloat(row3.w),
            m41: CGFloat(row4.x), m42: CGFloat(row4.y), m43: CGFloat(row4.z), m44: CGFloat(row4.w)
        )
    }
}
#endif

import Foundation

/// A row-vector 4×4 matrix in the same order as CATransform3D.
struct MotionMatrix: Equatable {
    let row1: SIMD4<Double>
    let row2: SIMD4<Double>
    let row3: SIMD4<Double>
    let row4: SIMD4<Double>

    static let identity = Self(
        row1: SIMD4(1, 0, 0, 0), row2: SIMD4(0, 1, 0, 0),
        row3: SIMD4(0, 0, 1, 0), row4: SIMD4(0, 0, 0, 1)
    )

    func transform(_ point: SIMD4<Double>) -> SIMD4<Double> {
        row1 * point.x + row2 * point.y + row3 * point.z + row4 * point.w
    }

    static func * (lhs: Self, rhs: Self) -> Self {
        Self(
            row1: rhs.transform(lhs.row1), row2: rhs.transform(lhs.row2),
            row3: rhs.transform(lhs.row3), row4: rhs.transform(lhs.row4)
        )
    }

    fileprivate var isFinite: Bool {
        [row1, row2, row3, row4].allSatisfy { row in
            row.x.isFinite && row.y.isFinite && row.z.isFinite && row.w.isFinite
        }
    }

    fileprivate static func translation(x: Double, y: Double, z: Double = 0) -> Self {
        Self(row1: identity.row1, row2: identity.row2, row3: identity.row3, row4: SIMD4(x, y, z, 1))
    }

    fileprivate static func scale(x: Double, y: Double, z: Double) -> Self {
        Self(row1: SIMD4(x, 0, 0, 0), row2: SIMD4(0, y, 0, 0), row3: SIMD4(0, 0, z, 0), row4: identity.row4)
    }

    fileprivate static func rotationX(_ angle: Double) -> Self {
        let c = cos(angle)
        let s = sin(angle)
        return Self(row1: identity.row1, row2: SIMD4(0, c, s, 0), row3: SIMD4(0, -s, c, 0), row4: identity.row4)
    }

    fileprivate static func rotationY(_ angle: Double) -> Self {
        let c = cos(angle)
        let s = sin(angle)
        return Self(row1: SIMD4(c, 0, -s, 0), row2: identity.row2, row3: SIMD4(s, 0, c, 0), row4: identity.row4)
    }

    fileprivate static func rotationZ(_ angle: Double) -> Self {
        let c = cos(angle)
        let s = sin(angle)
        return Self(row1: SIMD4(c, s, 0, 0), row2: SIMD4(-s, c, 0, 0), row3: identity.row3, row4: identity.row4)
    }

    fileprivate static func perspective(depth: Double) -> Self {
        Self(row1: identity.row1, row2: identity.row2, row3: SIMD4(0, 0, 1, -1 / depth), row4: identity.row4)
    }
}

struct MotionProjection: Equatable {
    let matrix: MotionMatrix
    let isVisible: Bool
}

enum MotionGeometry {
    static let perspectiveDepth = 800.0

    /// `pivotX` and `pivotY` are the renderer's origin, in unit coordinates of its bounds.
    /// The pose itself always uses the bounds center, with x right, y down, and z toward the viewer.
    /// Points rotate about X, Y, then Z, followed by scale, translation, and perspective.
    static func projection(
        for pose: MotionPose,
        width: Double,
        height: Double,
        pivotX: Double = 0.5,
        pivotY: Double = 0.5
    ) -> MotionProjection {
        guard width.isFinite, width >= 0, height.isFinite, height >= 0, pivotX.isFinite, pivotY.isFinite else {
            return MotionProjection(matrix: .identity, isVisible: false)
        }

        let centered = MotionMatrix.rotationX(pose.rotateX)
            * .rotationY(pose.rotateY)
            * .rotationZ(pose.rotateZ)
            * .scale(x: pose.scaleX, y: pose.scaleY, z: pose.scaleZ)
            * .translation(x: pose.translateX, y: pose.translateY, z: pose.translateZ)
            * .perspective(depth: perspectiveDepth)

        let centerX = width * (0.5 - pivotX)
        let centerY = height * (0.5 - pivotY)
        let matrix = MotionMatrix.translation(x: -centerX, y: -centerY)
            * centered
            * .translation(x: centerX, y: centerY)
        guard matrix.isFinite else { return MotionProjection(matrix: .identity, isVisible: false) }

        let halfWidth = width / 2
        let halfHeight = height / 2
        let visible = [-halfWidth, halfWidth].allSatisfy { x in
            [-halfHeight, halfHeight].allSatisfy { y in
                let w = centered.row1.w * x + centered.row2.w * y + centered.row4.w
                return w.isFinite && w > 0
            }
        }
        return MotionProjection(matrix: matrix, isVisible: visible)
    }
}

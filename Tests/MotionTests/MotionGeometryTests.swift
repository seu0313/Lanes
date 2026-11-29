import XCTest
@testable import Motion

final class MotionGeometryTests: XCTestCase {
    func testTranslationAndPerspectiveDepth() {
        let projection = MotionGeometry.projection(
            for: MotionPose(translateX: 25, translateY: -10, translateZ: 400), width: 200, height: 80
        )
        XCTAssertTrue(projection.isVisible)
        let point = projection.matrix.transform(SIMD4(10, 20, 0, 1))
        XCTAssertEqual(point.w, 0.5)
        XCTAssertEqual(point.x / point.w, 70)
        XCTAssertEqual(point.y / point.w, 20)
    }

    func testRotationOrderThenScaleAndTranslation() {
        let projection = MotionGeometry.projection(
            for: MotionPose(translateX: 4, translateY: 5, translateZ: 8, scaleX: 2, scaleY: 3, scaleZ: 4,
                            rotateX: .pi / 2, rotateY: .pi / 2, rotateZ: .pi / 2),
            width: 8, height: 6
        )
        let point = projection.matrix.transform(SIMD4(2, 3, 0, 1))
        XCTAssertTrue(projection.isVisible)
        XCTAssertEqual(point.x, 4, accuracy: 1e-12)
        XCTAssertEqual(point.y, 14, accuracy: 1e-12)
        XCTAssertEqual(point.z, 0, accuracy: 1e-12)
        XCTAssertEqual(point.w, 1, accuracy: 1e-12)
    }

    func testNoncentralRendererOriginsPreserveActualBoundsCenter() {
        let width = 120.0
        let height = 40.0
        let pose = MotionPose(translateZ: 200, scaleX: 2, rotateX: .pi / 4, rotateZ: .pi / 2)
        let center = MotionGeometry.projection(for: pose, width: width, height: height)
        for pivot in [SIMD2(0.0, 0.0), SIMD2(0.25, 0.75), SIMD2(1.25, -0.5)] {
            let shifted = MotionGeometry.projection(for: pose, width: width, height: height, pivotX: pivot.x, pivotY: pivot.y)
            XCTAssertEqual(center.isVisible, shifted.isVisible)
            let offsetX = width * (0.5 - pivot.x)
            let offsetY = height * (0.5 - pivot.y)
            let centeredPoint = center.matrix.transform(SIMD4(-18, 7, 0, 1))
            let shiftedPoint = shifted.matrix.transform(SIMD4(-18 + offsetX, 7 + offsetY, 0, 1))
            XCTAssertEqual(shiftedPoint.w, centeredPoint.w, accuracy: 1e-12)
            XCTAssertEqual(shiftedPoint.x / shiftedPoint.w - offsetX, centeredPoint.x / centeredPoint.w, accuracy: 1e-12)
            XCTAssertEqual(shiftedPoint.y / shiftedPoint.w - offsetY, centeredPoint.y / centeredPoint.w, accuracy: 1e-12)
        }
    }

    func testHidesWhenAnyCornerReachesOrCrossesPerspectivePlane() {
        let rotated = MotionPose(translateZ: 750, rotateY: .pi / 2)
        XCTAssertTrue(MotionGeometry.projection(for: rotated, width: 98, height: 20).isVisible)
        XCTAssertFalse(MotionGeometry.projection(for: rotated, width: 100, height: 20).isVisible)
        XCTAssertFalse(MotionGeometry.projection(for: rotated, width: 102, height: 20, pivotX: 0, pivotY: 0).isVisible)
        XCTAssertFalse(MotionGeometry.projection(for: MotionPose(translateZ: 800), width: 0, height: 0).isVisible)
    }

    func testInvalidGeometryDoesNotReturnNonfiniteMatrix() {
        for projection in [
            MotionGeometry.projection(for: MotionPose(), width: .nan, height: 10),
            MotionGeometry.projection(for: MotionPose(translateX: .greatestFiniteMagnitude), width: .greatestFiniteMagnitude,
                                      height: 10, pivotX: -2),
        ] {
            XCTAssertFalse(projection.isVisible)
            XCTAssertEqual(projection.matrix, .identity)
        }
    }
}

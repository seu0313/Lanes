import { identityTransform, type MotionTransform } from './values.js';

export interface MotionProjection {
  /** Row-major row-vector matrix, in the same argument order as CSS `matrix3d`. */
  readonly matrix: readonly number[];
  readonly isVisible: boolean;
}

const identity = Object.freeze([1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1]);
const perspectiveDepth = 800;

function multiply(a: readonly number[], b: readonly number[]): number[] {
  return a.map((_, index) => {
    const row = index - index % 4;
    const column = index % 4;
    return a[row] * b[column] + a[row + 1] * b[4 + column]
      + a[row + 2] * b[8 + column] + a[row + 3] * b[12 + column];
  });
}

/** Projects a centered border box using rotation X → Y → Z, scale, translation and perspective. */
export function projectMotion(pose: Partial<MotionTransform>, width: number, height: number): MotionProjection {
  if (!Number.isFinite(width) || width < 0 || !Number.isFinite(height) || height < 0) {
    return { matrix: identity, isVisible: false };
  }
  const { translateX, translateY, translateZ, scaleX, scaleY, scaleZ, rotateX, rotateY, rotateZ } = {
    ...identityTransform, ...pose,
  };
  const cx = Math.cos(rotateX);
  const sx = Math.sin(rotateX);
  const cy = Math.cos(rotateY);
  const sy = Math.sin(rotateY);
  const cz = Math.cos(rotateZ);
  const sz = Math.sin(rotateZ);
  const x = [1, 0, 0, 0, 0, cx, sx, 0, 0, -sx, cx, 0, 0, 0, 0, 1];
  const y = [cy, 0, -sy, 0, 0, 1, 0, 0, sy, 0, cy, 0, 0, 0, 0, 1];
  const z = [cz, sz, 0, 0, -sz, cz, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1];
  const scale = [scaleX, 0, 0, 0, 0, scaleY, 0, 0, 0, 0, scaleZ, 0, 0, 0, 0, 1];
  const translate = [1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, translateX, translateY, translateZ, 1];
  const perspective = [1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, -1 / perspectiveDepth, 0, 0, 0, 1];
  const matrix = [y, z, scale, translate, perspective].reduce(multiply, x);
  if (!matrix.every(Number.isFinite)) return { matrix: identity, isVisible: false };

  const isVisible = [-width / 2, width / 2].every(x => [-height / 2, height / 2].every(y => {
    const w = matrix[3] * x + matrix[7] * y + matrix[15];
    return Number.isFinite(w) && w > 0;
  }));
  return { matrix, isVisible };
}

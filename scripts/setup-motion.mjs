import { spawnSync } from 'node:child_process';
import { existsSync } from 'node:fs';
import { fileURLToPath } from 'node:url';

const root = new URL('../', import.meta.url);
const checkout = 'vendor/project-c';
const requiredFiles = ['react/src/core.ts', 'shared/arrival.motion.json'];

function hasMotionSource() {
  return requiredFiles.every(file => existsSync(new URL(`${checkout}/${file}`, root)));
}

if (!hasMotionSource()) {
  const result = spawnSync('git', ['submodule', 'update', '--init', '--checkout', '--', checkout], {
    cwd: fileURLToPath(root),
    stdio: 'inherit',
  });
  if (result.status !== 0 || !hasMotionSource()) {
    if (result.error) console.error(result.error.message);
    console.error('Motion source is missing. Use a Git checkout with SSH access to project-c, then run npm run setup:motion.');
    process.exitCode = 1;
  }
}

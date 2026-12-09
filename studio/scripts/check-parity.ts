import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { existsSync, mkdtempSync, readFileSync, readdirSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join, resolve } from 'node:path';
import { compileMotion, type MotionDocument } from '../../react/src/core.js';
import { demoProject, generateTransition } from '../src/project';
import { hexColor, makeLayer } from '../src/scene';

function compare(actual: unknown, expected: unknown, label: string) {
  if (typeof expected === 'number') {
    assert.ok(typeof actual === 'number' && Math.abs(actual - expected) <= 1e-8, label);
  } else if (expected && typeof expected === 'object') {
    assert.ok(actual && typeof actual === 'object', label);
    assert.deepEqual(Object.keys(actual).sort(), Object.keys(expected).sort(), label);
    for (const [key, value] of Object.entries(expected)) {
      compare((actual as Record<string, unknown>)[key], value, label + '.' + key);
    }
  } else assert.equal(actual, expected, label);
}

const upstream = resolve(process.env.MOTION_SOURCE ?? '..');
const sources = join(upstream, 'ios', 'Sources', 'Lanes');
const android = join(upstream, 'android');
if (!existsSync(join(sources, 'MotionDocument.swift')) || !existsSync(join(android, 'gradlew'))) {
  console.error(`Motion native sources were not found at ${upstream}. Run from studio/ in the repository or set MOTION_SOURCE to the repository root.`);
  process.exit(1);
}

const build = mkdtempSync(join(tmpdir(), 'lanes-studio-parity-'));
const swift = join(build, 'swift-sampler');
const fixture = join(build, 'studio.lanes.json');
const swiftJSON = join(build, 'swift.json');
const androidJSON = join(build, 'android.json');

try {
  execFileSync('swiftc', ['-o', swift, 'scripts/parity.swift', ...readdirSync(sources)
    .filter(name => name.endsWith('.swift')).map(name => join(sources, name))], { stdio: 'inherit' });
  const arrival = demoProject().motion;
  const base = { ...makeLayer('box', 'Box', 'shape', 12, 70), radius: 0, opacity: 0.25 };
  const end = { ...base, x: 54, width: 180, opacity: 0.9, color: hexColor('#adb7fc') };
  const generated: MotionDocument = { version: 1, nodes: generateTransition([{ start: base, end }], new Set()),
    reducedMotionNodes: generateTransition([{ start: base, end: { ...base, opacity: 0.9 } }], new Set()) };
  for (const [name, model] of [['Arrival', arrival], ['Generated transition', generated]] as const) {
    writeFileSync(fixture, JSON.stringify(model));
    execFileSync(swift, [fixture, swiftJSON], { stdio: 'inherit' });
    execFileSync('./gradlew', ['--quiet', '--init-script', resolve('scripts/parity.gradle'), ':lanes-core:sampleStudioMotion',
      '-PstudioSampler=' + resolve('scripts/StudioParity.java'), '-PstudioMotion=' + fixture, '-PstudioOutput=' + androidJSON,
      ...(process.env.MOTION_STUDIO_GRADLE_OFFLINE === '1' ? ['--offline'] : []),
    ], { cwd: android, stdio: 'inherit' });
    const expected = [false, true].map(reducedMotion => {
      const timeline = compileMotion(model, { reducedMotion });
      const sampler = timeline.resolve();
      return { duration: timeline.duration, samples: [0, timeline.duration / 2, timeline.duration].map(time => sampler.sample(time)) };
    });
    compare(JSON.parse(readFileSync(swiftJSON, 'utf8')), expected, 'Swift');
    compare(JSON.parse(readFileSync(androidJSON, 'utf8')), expected, 'Android');
    console.log(name + ' · Swift, Android and React match in both branches.');
  }
} finally {
  rmSync(build, { recursive: true, force: true });
}

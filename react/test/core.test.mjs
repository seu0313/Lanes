import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { test } from 'node:test';
import { compileMotion, projectMotion } from '../dist/library/core.js';
import { MotionPlayback } from '../dist/library/playback.js';

const fixture = file => JSON.parse(readFileSync(new URL(`../../shared/${file}`, import.meta.url), 'utf8'));
const parity = fixture('parity.lanes.json');
const expected = fixture('parity.expected.json');

function approximately(actual, expected, path, epsilon = 1e-8) {
  if (typeof expected === 'number') {
    assert.ok(Math.abs(actual - expected) <= epsilon, `${path}: expected ${expected}, received ${actual}`);
    return;
  }
  assert.deepEqual(Object.keys(actual).sort(), Object.keys(expected).sort(), path);
  for (const key of Object.keys(expected)) approximately(actual[key], expected[key], `${path}.${key}`, epsilon);
}

for (const { reducedMotion, duration, baselines, samples } of expected.cases) {
  test(`matches the shared fixture with reduced motion ${reducedMotion}`, () => {
    const compiled = compileMotion(parity, { reducedMotion });
    approximately(compiled.duration, duration, 'duration');
    const sampler = compiled.resolve(baselines);
    for (const { time, targets } of samples) approximately(sampler.sample(time), targets, `time ${time}`);
  });

  test(`seeks and reverses the shared fixture with reduced motion ${reducedMotion}`, () => {
    let tick;
    let frame;
    const playback = new MotionPlayback({
      now: () => 0,
      request: callback => { tick = callback; return 0; },
      cancel: () => { tick = undefined; },
    });
    const outcomes = [];
    playback.play(compileMotion(parity, { reducedMotion }), 1, {
      capture: () => baselines,
      available: () => true,
      apply: sample => { frame = sample; },
    }, outcome => outcomes.push(outcome), true);

    for (const { time, targets } of samples) {
      playback.seek(time);
      approximately(frame, targets, `seek ${time}`);
    }
    assert.equal(playback.isRunning, false);
    playback.resume('backward');
    for (const { time, targets } of [...samples].reverse()) {
      tick(duration - time);
      approximately(frame, targets, `backward ${time}`);
    }
    assert.equal(playback.currentTime, 0);
    assert.deepEqual(outcomes, ['finished']);
  });
}

const document = (...nodes) => ({ version: 1, nodes });
const lane = (target, ...steps) => ({ type: 'lane', target, steps });
const step = (duration, ...effects) => ({ duration, effects });

test('scale expands before validation, adjacent spans inherit, and empty steps hold', () => {
  const first = lane('card', step(1, { property: 'scale', to: 2 }), step(0.5));
  const second = lane('card', step(1, { property: 'scaleY', to: 4 }));
  assert.throws(() => compileMotion(document({ type: 'parallel', children: [first, second] })), /Overlapping writes for card.scaleY/);
  const compiled = compileMotion(document(first, second));
  assert.equal(compiled.duration, 2.5);
  const sampled = compiled.resolve();
  assert.deepEqual(sampled.sample(1.25), { card: { scaleX: 2, scaleY: 2, scaleZ: 2 } });
  assert.deepEqual(sampled.sample(2), { card: { scaleX: 2, scaleY: 3, scaleZ: 2 } });
});

test('rejects invalid timing, target IDs, easing, endpoints and inactive branches', () => {
  assert.throws(() => compileMotion({ version: 2, nodes: [] }), /Lanes JSON v1/);
  assert.throws(() => compileMotion(document(lane('', step(1)))), /nonempty string/);
  assert.throws(() => compileMotion(document(lane('card', step(0)))), /positive and finite/);
  assert.throws(() => compileMotion(document(lane('card', step(Number.MAX_VALUE), step(1)))), /overflows timeline time/);
  assert.throws(() => compileMotion(document({ type: 'stagger', delay: -1, children: [] })), /nonnegative and finite/);
  assert.throws(() => compileMotion(document(lane('card', { ...step(1), easing: { type: 'spring', dampingRatio: 1, stiffness: 0 } }))), /valid easing/);
  assert.throws(() => compileMotion(document(lane('card', step(1, { property: 'opacity', to: 2 })))), /invalid for opacity/);
  assert.throws(() => compileMotion(document(lane('card', step(1, { property: 'backgroundColor', to: 0 })))), /invalid for backgroundColor/);
  assert.throws(() => compileMotion({ ...document(), reducedMotionNodes: [lane('card', step(0))] }), /reducedMotionNodes.*duration/);
  assert.throws(() => compileMotion({ ...document(lane('card', step(0))), reducedMotionNodes: [] }, { reducedMotion: true }), /nodes.*duration/);
});

test('handles arbitrary own target keys and treats a null fallback as omitted', () => {
  const doc = {
    ...document(lane('__proto__', step(1, { property: 'opacity', from: null, to: 1 }))),
    reducedMotionNodes: null,
    description: 'Unused key',
  };
  const compiled = compileMotion(doc, { reducedMotion: true });
  const baselines = JSON.parse('{"__proto__":{"opacity":0.25}}');
  assert.equal(compiled.resolve(baselines).sample(0).__proto__.opacity, 0.25);
  assert.equal(compiled.resolve().sample(0).__proto__.opacity, 1);
  assert.throws(() => compiled.resolve({ ['__proto__']: { opacity: -1 } }), /Invalid|invalid/);
  assert.deepEqual(compileMotion({ ...doc, reducedMotionNodes: [] }, { reducedMotion: true }).targets, []);
});

function transformPoint(matrix, point) {
  return point.map((_, column) => point.reduce((value, coordinate, row) => value + coordinate * matrix[row * 4 + column], 0));
}

test('projects with the Swift matrix order and rejects any nonvisible corner', () => {
  const projection = projectMotion({ translateX: 25, translateY: -10, translateZ: 400 }, 200, 80);
  assert.equal(projection.isVisible, true);
  const [x, y, z, w] = transformPoint(projection.matrix, [10, 20, 0, 1]);
  assert.deepEqual([x / w, y / w, z, w], [70, 20, 400, 0.5]);

  const rotated = projectMotion({
    translateX: 4, translateY: 5, translateZ: 8, scaleX: 2, scaleY: 3, scaleZ: 4,
    rotateX: Math.PI / 2, rotateY: Math.PI / 2, rotateZ: Math.PI / 2,
  }, 8, 6);
  approximately(transformPoint(rotated.matrix, [2, 3, 0, 1]), [4, 14, 0, 1], 'rotated point', 1e-12);
  const near = { translateZ: 750, rotateY: Math.PI / 2 };
  assert.equal(projectMotion(near, 98, 20).isVisible, true);
  assert.equal(projectMotion(near, 100, 20).isVisible, false);
  assert.equal(projectMotion({ translateZ: 800 }, 0, 0).isVisible, false);
  assert.equal(projectMotion({}, -1, 0).isVisible, false);
});

test('intervals group step properties by target in timeline order', () => {
  const compiled = compileMotion({"version":1,"nodes":[
  {"type":"lane","target":"card","steps":[
    {"duration":0.4,"effects":[{"property":"translateY","from":40,"to":0},{"property":"opacity","from":0,"to":1}]},
    {"duration":0.1,"effects":[]},
    {"duration":0.2,"effects":[{"property":"scale","to":1.05}]}
  ]},
  {"type":"stagger","delay":0.1,"children":[
    {"type":"lane","target":"title","steps":[{"duration":0.3,"effects":[{"property":"opacity","to":1}]}]},
    {"type":"lane","target":"card","steps":[{"duration":0.25,"effects":[{"property":"rotateZ","to":0.1}]}]}
  ]}
]});
  const expected = [
    ['card', 0, 0.4, ['translateY', 'opacity']],
    ['card', 0.5, 0.7, ['scaleX', 'scaleY', 'scaleZ']],
    ['card', 0.8, 1.05, ['rotateZ']],
    ['title', 0.7, 1, ['opacity']],
  ];
  assert.deepEqual(compiled.intervals.map(({ target, properties }) => [target, [...properties]]),
    expected.map(([target, , , properties]) => [target, properties]));
  compiled.intervals.forEach((interval, index) => {
    assert.ok(Math.abs(interval.start - expected[index][1]) < 1e-9);
    assert.ok(Math.abs(interval.end - expected[index][2]) < 1e-9);
  });
});

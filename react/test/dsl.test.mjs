import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { test } from 'node:test';
import { compileMotion, Lane, LanesDocument, MotionEasing, Timeline, TimelinePlayback } from '../dist/library/core.js';

const shared = JSON.parse(readFileSync(new URL('../../shared/arrival.lanes.json', import.meta.url), 'utf8'));
const texts = ['title', 'detail', 'action'];

/** The shared Arrival timeline, declared in code. */
const arrival = LanesDocument({
  timeline: Timeline({
    playback: TimelinePlayback.parallel,
    children: [
      Lane({
        target: 'card',
        motions: [{
          easing: MotionEasing.easeOut,
          duration: 0.18,
          translateY: { from: 46, to: -12 },
          scale: { from: 0.82, to: 1.04 },
          rotateX: { from: 0.28, to: -0.08 },
          opacity: { from: 0, to: 1 },
        }, {
          easing: MotionEasing.spring(0.68, 160),
          duration: 0.49,
          translateY: { to: 0 },
          scale: { to: 1 },
          rotateX: { to: 0 },
        }],
      }),
      Timeline({
        children: [
          Timeline({
            playback: TimelinePlayback.parallel,
            children: ['badge', ...texts].map(target => Lane({
              target,
              motions: [{ easing: MotionEasing.linear, duration: 0.25, opacity: { from: 0, to: 0 } }],
            })),
          }),
          Timeline({
            playback: TimelinePlayback.stagger(0.1),
            children: [
              Lane({
                target: 'badge',
                motions: [{
                  easing: MotionEasing.spring(0.65, 180),
                  duration: 0.48,
                  scale: { from: 0.56, to: 1 },
                  translateY: { from: 23, to: 0 },
                  opacity: { to: 1 },
                }],
              }),
              ...texts.map(target => Lane({
                target,
                motions: [{
                  easing: MotionEasing.spring(0.76, 150),
                  duration: 0.51,
                  translateY: { from: 29, to: 0 },
                  opacity: { to: 1 },
                }],
              })),
            ],
          }),
        ],
      }),
    ],
  }),
  reducedMotion: Timeline({
    playback: TimelinePlayback.parallel,
    children: ['card', 'badge', ...texts].map(target => Lane({
      target,
      motions: [{ easing: MotionEasing.easeOut, duration: 0.2, opacity: { from: 0, to: 1 } }],
    })),
  }),
});

function assertSameSamples(expected, actual, branches) {
  for (const reducedMotion of branches) {
    const want = compileMotion(expected, { reducedMotion });
    const got = compileMotion(actual, { reducedMotion });
    assert.equal(got.duration, want.duration);
    assert.deepEqual(got.intervals, want.intervals);
    const wantSampler = want.resolve();
    const gotSampler = got.resolve();
    for (let index = -2; index <= 200; index += 1) {
      assert.deepEqual(gotSampler.sample(index / 100), wantSampler.sample(index / 100), `t=${index / 100}`);
    }
  }
}

test('declared Arrival samples like the shared document', () => {
  assertSameSamples(shared, arrival, [false, true]);
});

test('a repeating lane samples like its JSON', () => {
  const declared = LanesDocument({
    timeline: Lane({
      target: 'dot',
      playCount: 3,
      motions: [
        { easing: MotionEasing.linear, duration: 0.25, translateY: { to: -8 }, opacity: { from: 0, to: 1 } },
        { easing: MotionEasing.linear, duration: 0.0625 },
      ],
    }),
  });
  const json = {
    version: 1,
    nodes: [{
      type: 'lane', target: 'dot', playCount: 3, steps: [
        { duration: 0.25, effects: [{ property: 'translateY', to: -8 }, { property: 'opacity', from: 0, to: 1 }] },
        { duration: 0.0625, effects: [] },
      ],
    }],
  };
  assertSameSamples(json, declared, [false]);
  assert.deepEqual(compileMotion(declared).intervals.map(({ start }) => start), [0, 0.3125, 0.625]);
  const sampler = compileMotion(declared).resolve({ dot: { translateY: 2 } });
  assert.equal(sampler.sample(0.625).dot.translateY, 2);
  assert.equal(sampler.sample(0.5).dot.translateY, -5.5);
  assert.equal(sampler.sample(2).dot.translateY, -8);
});

test('a declared timeline is a plain Lanes JSON document', () => {
  const declared = LanesDocument({ timeline: Lane({ target: 'card', motions: [{ opacity: { to: 0.5 } }] }) });
  assert.deepEqual(JSON.parse(JSON.stringify(declared)), {
    version: 1,
    nodes: [{ type: 'lane', target: 'card', steps: [{ duration: 0.3, easing: { type: 'easeInOut' }, effects: [{ property: 'opacity', to: 0.5 }] }] }],
  });
});

test('invalid declarations fail like invalid documents', () => {
  const declare = (timeline, reducedMotion) => () => LanesDocument({ timeline, reducedMotion });
  assert.throws(declare(Lane({ target: '', motions: [{}] })));
  assert.throws(declare(Lane({ target: 'card', motions: [{ duration: 0 }] })));
  assert.throws(declare(Lane({ target: 'card', motions: [{ opacity: { to: 1.5 } }] })));
  assert.throws(declare(Lane({ target: 'card', playCount: 0, motions: [{}] })));
  assert.throws(declare(Lane({ target: 'card', playCount: 1.5, motions: [{}] })));
  assert.throws(declare(Timeline({ playback: TimelinePlayback.stagger(-1), children: [] })));
  assert.throws(declare(Timeline({
    playback: TimelinePlayback.parallel,
    children: [Lane({ target: 'card', motions: [{ scale: { to: 2 } }] }), Lane({ target: 'card', motions: [{ scaleY: { to: 1 } }] })],
  })));
  assert.throws(declare(Lane({ target: 'card', motions: [{}] }), Lane({ target: 'card', motions: [{ duration: -1 }] })));
});

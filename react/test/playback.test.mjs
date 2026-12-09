import assert from 'node:assert/strict';
import { test } from 'node:test';
import { MotionPlayer } from '../dist/library/index.js';
import { createMotionControls } from '../dist/library/controls.js';

class Clock {
  time = 10;
  next = 0;
  pending = new Map();

  now() { return this.time; }
  request(callback) {
    const handle = this.next++;
    this.pending.set(handle, callback);
    return handle;
  }
  cancel(handle) { this.pending.delete(handle); }
  tick(time) {
    assert.equal(this.pending.size, 1);
    const [handle, callback] = this.pending.entries().next().value;
    this.pending.delete(handle);
    callback(time);
    return callback;
  }
}

function element(opacity = '0.2') {
  return {
    isConnected: true,
    offsetWidth: 100,
    offsetHeight: 100,
    style: { opacity },
    ownerDocument: { defaultView: { getComputedStyle: target => target.style } },
  };
}

function timeline(effects = [{ property: 'opacity', to: 1 }], duration = 1) {
  return { version: 1, nodes: [{ type: 'lane', target: 'card', steps: [{ duration, effects }] }] };
}

test('captures once, rejects busy, ignores backward time, repeats, and applies the exact final frame', () => {
  const clock = new Clock();
  const player = new MotionPlayer(clock);
  const card = element();
  player.bind('card', card);
  const completed = [];
  player.play(timeline(), { repeating: 2, onComplete: outcome => completed.push([outcome, player.isRunning]) });
  assert.equal(card.style.opacity, '0.2');
  assert.throws(() => player.play(timeline()), /already running/);
  clock.tick(10.5);
  assert.equal(card.style.opacity, '0.6');
  clock.tick(10.125);
  assert.equal(card.style.opacity, '0.6');
  clock.tick(NaN);
  assert.equal(card.style.opacity, '0.6');
  clock.tick(11);
  assert.equal(card.style.opacity, '0.2');
  clock.tick(14);
  assert.equal(card.style.opacity, '1');
  assert.equal(card.style.transform, undefined);
  assert.deepEqual(completed, [['finished', false]]);
  assert.equal(clock.pending.size, 0);
});

test('release and disconnection stop playback, and stale frames leave a replacement alone', () => {
  const clock = new Clock();
  const player = new MotionPlayer(clock);
  const previous = element();
  const release = player.bind('card', previous);
  const outcomes = [];
  player.play(timeline(), { repeating: 'forever', onComplete: outcome => outcomes.push(outcome) });
  const staleTick = clock.tick(10.75);
  assert.equal(previous.style.opacity, '0.8');
  release();
  assert.deepEqual(outcomes, ['targetLost']);
  assert.equal(clock.pending.size, 0);

  const next = element('0.4');
  player.bind('card', next);
  player.play(timeline(), { onComplete: outcome => outcomes.push(outcome) });
  release();
  staleTick(100);
  assert.equal(next.style.opacity, '0.4');
  next.isConnected = false;
  clock.tick(10.25);
  assert.equal(next.style.opacity, '0.4');
  assert.deepEqual(outcomes, ['targetLost', 'targetLost']);
  assert.equal(clock.pending.size, 0);
});

test('cancellation preserves the sampled pose and can start another run from completion', () => {
  const clock = new Clock();
  const player = new MotionPlayer(clock);
  const card = element();
  player.bind('card', card);
  const rotate = { property: 'rotateX', to: 0.5 };
  player.play(timeline([rotate]), {
    onComplete: outcome => {
      assert.equal(outcome, 'cancelled');
      player.play(timeline([{ property: 'translateX', to: 40 }]));
    },
  });
  clock.tick(10.5);
  const cancelled = card.style.transform;
  player.cancel();
  assert.equal(card.style.transform, cancelled);
  assert.equal(card.style.transformOrigin, '50% 50%');
  clock.tick(11);
  const values = card.style.transform.slice(9, -1).split(',').map(Number);
  assert.equal(values[12], 40);
  assert.equal(values[6], Math.sin(0.25));
  assert.equal(card.style.opacity, '0.2');
  assert.equal(clock.pending.size, 0);
});

test('preflight and wait-only runs leave the clock and target styles untouched', () => {
  const clock = new Clock();
  clock.now = () => assert.fail('clock read during preflight or wait-only run');
  const player = new MotionPlayer(clock);
  assert.throws(() => player.play(timeline()), /Missing Motion target card/);
  const card = element();
  player.bind('card', card);
  assert.throws(() => player.play(timeline(), { repeating: 0 }), /repeat count/);
  assert.throws(() => player.bind('card', element()), /already bound/);
  assert.throws(() => player.bind('another', card), /already bound/);
  const outcomes = [];
  player.play(timeline([]), { repeating: 'forever', onComplete: outcome => outcomes.push(outcome) });
  assert.deepEqual(outcomes, ['finished']);
  assert.deepEqual(card.style, { opacity: '0.2' });
  assert.equal(clock.pending.size, 0);
});

test('writes premultiplied sRGB samples to CSS and clips a transform without changing its opacity', () => {
  const clock = new Clock();
  const player = new MotionPlayer(clock);
  const card = element();
  card.style.backgroundColor = 'rgba(255, 0, 0, 0.2)';
  player.bind('card', card);
  player.play(timeline([
    { property: 'translateZ', from: 800, to: 0 },
    { property: 'backgroundColor', to: { red: 0, green: 0, blue: 1, alpha: 0.6 } },
  ]));
  assert.equal(card.style.transform, 'matrix3d(0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,1)');
  assert.equal(card.style.opacity, '0.2');
  assert.equal(card.style.backgroundColor, 'color(srgb 1 0 0 / 0.2)');
  clock.tick(10.5);
  const [, red, green, blue, alpha] = /^color\(srgb (\S+) (\S+) (\S+) \/ (\S+)\)$/.exec(card.style.backgroundColor).map(Number);
  assert.ok(Math.abs(red - 0.5370987304831942) <= 1e-8);
  assert.equal(green, 0);
  assert.ok(Math.abs(blue - 0.8808250210902997) <= 1e-8);
  assert.equal(alpha, 0.4);
  clock.tick(11);
  assert.equal(card.style.backgroundColor, 'color(srgb 0 0 1 / 0.6)');
});

test('scene targets stay stable and reject a duplicate without replacing the original', () => {
  const clock = new Clock();
  const outcomes = [];
  const { controls } = createMotionControls(new MotionPlayer(clock), () => ({
    document: timeline(),
    options: { onComplete: outcome => outcomes.push(outcome) },
  }));
  const card = controls.target('card');
  const original = element();
  const replacement = element('0.4');

  assert.equal(card, controls.target('card'));
  assert.throws(() => controls.play(), /Missing Motion target card/);
  card(original);
  controls.play();
  card(original);
  assert.throws(() => card(replacement), /"card".*more than one element/);
  clock.tick(10.5);
  assert.equal(original.style.opacity, '0.6');
  assert.equal(replacement.style.opacity, '0.4');
  card(null);
  assert.deepEqual(outcomes, ['targetLost']);
  card(replacement);
  controls.play();
  clock.tick(11);
  assert.equal(replacement.style.opacity, '1');
  assert.deepEqual(outcomes, ['targetLost', 'finished']);
});

test('scene replay silently replaces a run and reads the current document and options', () => {
  const clock = new Clock();
  const outcomes = [];
  let inputs = {
    document: timeline(),
    options: { onComplete: outcome => outcomes.push(['old', outcome]) },
  };
  const { controls } = createMotionControls(new MotionPlayer(clock), () => inputs);
  const card = element();
  controls.target('card')(card);
  controls.play();
  const staleTick = clock.tick(10.5);
  inputs = {
    document: timeline([{ property: 'opacity', to: 0.8 }], 0.5),
    options: { onComplete: outcome => outcomes.push(['new', outcome]) },
  };
  assert.equal(card.style.opacity, '0.6');
  controls.play();
  staleTick(11);
  assert.equal(card.style.opacity, '0.6');
  assert.deepEqual(outcomes, []);
  clock.tick(10.5);
  assert.equal(card.style.opacity, '0.8');
  assert.deepEqual(outcomes, [['new', 'finished']]);

  inputs.document = { version: 2, nodes: [] };
  assert.throws(() => controls.play(), /Lanes JSON v1/);
  assert.equal(clock.pending.size, 0);
  assert.equal(card.style.opacity, '0.8');
});

test('scene cleanup is silent and explicit cancel reports once across reuse', () => {
  const clock = new Clock();
  const outcomes = [];
  const { controls, dispose } = createMotionControls(new MotionPlayer(clock), () => ({
    document: timeline(),
    options: { onComplete: outcome => outcomes.push(outcome) },
  }));
  const card = controls.target('card');
  const target = element();
  card(target);
  controls.play();
  dispose();
  card(null);
  assert.equal(clock.pending.size, 0);
  assert.deepEqual(outcomes, []);

  card(target);
  controls.play();
  controls.cancel();
  controls.cancel();
  assert.deepEqual(outcomes, ['cancelled']);
});

test('scene controls pause, resume, change direction and restart with one baseline', () => {
  const clock = new Clock();
  const document = timeline();
  const outcomes = [];
  const { controls } = createMotionControls(new MotionPlayer(clock), () => ({
    document, options: { onComplete: outcome => outcomes.push(outcome) },
  }));
  const card = element('0.25');
  controls.target('card')(card);
  controls.seek(0.5);
  assert.equal(card.style.opacity, '0.625');
  assert.equal(controls.duration, 1);
  assert.equal(controls.isPlaying, false);
  controls.play();
  const stale = clock.tick(10.25);
  controls.pause();
  assert.equal(card.style.opacity, '0.8125');
  assert.equal(clock.pending.size, 0);
  clock.time = 11;
  controls.backward.play();
  stale(12);
  assert.equal(controls.currentTime, 0.75);
  clock.tick(11.25);
  assert.equal(card.style.opacity, '0.625');
  clock.time = 12;
  controls.play();
  clock.tick(12.5);
  assert.equal(card.style.opacity, '1');
  assert.deepEqual(outcomes, ['finished']);
  controls.restart();
  assert.equal(card.style.opacity, '0.25');
});

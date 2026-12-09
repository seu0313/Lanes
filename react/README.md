# Lanes for React

Run these commands from `react/` with Node 22.12 or later, or Node 20.19 or later on the Node 20 line.

```sh
npm ci
npm run dev
npm test
npm run build
```

`npm run dev` serves the Arrival demo with a lane chart beside the scene. `npm test` compiles the library and runs the shared parity fixture and deterministic playback tests. `npm run build` emits the ESM library and TypeScript declarations in `dist/library/` and a static demo in `dist/demo/`. Use `npm run preview` to serve the built demo. The demo imports the same source timeline as the native demos. [Arrival timeline](../shared/arrival.lanes.json)

<p align="center"><img src="../docs/media/react-demo.gif" width="720" alt="The web demo playing Arrival forward and backward beside its lane chart"></p>

To install a local build into another React app, pack the library from `react/` and install the resulting tarball from the app directory.

```sh
npm run build:library
npm pack
cd /path/to/react-app
npm install /path/to/lanes/react/lanes-react-0.1.0.tgz
```

## Play a timeline in React

```tsx
import { useLanes } from '@lanes/react';

const timeline = {
  version: 1,
  nodes: [{
    type: 'lane',
    target: 'title',
    steps: [{ duration: 0.35, effects: [{ property: 'translateY', from: 20, to: 0 }] }],
  }],
};

export function Example() {
  const intro = useLanes(timeline);

  return (
    <>
      <h1 ref={intro.target('title')}>Arrival confirmed</h1>
      <button onClick={intro.play}>Play</button>
      <button onClick={intro.pause}>Pause</button>
      <button onClick={() => intro.seek(0.25)}>Seek to 0.25 seconds</button>
      <button onClick={intro.backward.play}>Backward</button>
    </>
  );
}
```

Each effect-bearing ID needs one mounted HTML element. `intro.target(id)` returns the same ref on every render, so you can use it in a list. Play from a button handler or a layout effect in the component that owns the hook.

`intro.play()` starts or resumes forward playback. Use `intro.backward.play()` to play from the same position toward zero and `intro.restart()` for a Replay button. Forward play at the end starts from zero. Backward play at zero starts at the end of a finite timeline or at the first repeat boundary for an infinite timeline.

`intro.seek(seconds)` applies the requested frame immediately and keeps playback running or paused. Read `currentTime`, `duration`, and `isPlaying` when rendering controls. The Arrival demo polls these values once per animation frame to move its lane chart playhead. The getters do not trigger React renders.

Pass `onComplete` to receive `'finished'`, `'cancelled'` from an explicit `intro.cancel()`, or `'targetLost'` when an active target disappears. The hook unmounts silently. Document, repeat count, and reduced-motion changes select a new timeline on the next play or seek. Playback defaults to the OS reduced-motion preference and one iteration. Pass `reducedMotion` to override the preference or `repeating` as a positive integer or `'forever'`.

## Declare a timeline in TypeScript

`Timeline`, `Lane`, and `LanesDocument` mirror the Swift DSL with plain objects. Each motion lists its `easing`, its `duration` in seconds, and the properties it changes. `Lane` plays its motions in order and repeats them `playCount` times. `Timeline` places its children with `TimelinePlayback.serial`, `parallel`, or `stagger(delay)` and defaults to serial. `LanesDocument` returns a Lanes JSON document, so pass it to `useLanes`, `compileMotion`, or `JSON.stringify` like any loaded document.

```ts
import { Lane, LanesDocument, MotionEasing, Timeline, TimelinePlayback } from '@lanes/react';

const texts = ['title', 'detail', 'action'];

export const arrival = LanesDocument({
  timeline: Timeline({
    playback: TimelinePlayback.parallel,
    children: [
      Lane({
        target: 'card',
        motions: [{
          easing: MotionEasing.easeOut,
          duration: 0.18,
          translateY: { from: 46, to: -12 },
          opacity: { from: 0, to: 1 },
        }, {
          easing: MotionEasing.spring(0.68, 160),
          duration: 0.49,
          translateY: { to: 0 },
        }],
      }),
      Timeline({
        playback: TimelinePlayback.stagger(0.1),
        children: texts.map(target => Lane({
          target,
          motions: [{ duration: 0.51, translateY: { from: 29, to: 0 }, opacity: { from: 0, to: 1 } }],
        })),
      }),
      Lane({
        target: 'badge',
        playCount: 2,
        motions: [
          { easing: MotionEasing.easeOut, duration: 0.2, translateY: { to: -6 } },
          { easing: MotionEasing.easeIn, duration: 0.2, translateY: { to: 0 } },
        ],
      }),
    ],
  }),
  reducedMotion: Timeline({
    playback: TimelinePlayback.parallel,
    children: ['card', 'badge', ...texts].map(target => Lane({
      target,
      motions: [{ duration: 0.2, opacity: { from: 0, to: 1 } }],
    })),
  }),
});
```

A motion defaults to 0.3 seconds with `easeInOut`, like the Swift initializer. A motion without properties holds for its duration. An omitted `from` starts from the value at that moment. `to` is required because Lanes JSON requires it. `LanesDocument` validates both branches and throws the same errors as `compileMotion`.

## Low-level API

Use `useLanesPlayer` and `useLanesTarget` when you manage a `MotionPlayer` and its registrations yourself, for example to share one player across components. The low-level `player.play(document, options)` rejects concurrent playback.
For seekable playback with the low-level player, call `player.prepare(document, options)` after binding targets. Then use `resume()`, `resume('backward')`, `pause()`, and `seek(seconds)`.

Each registration starts with an identity logical transform, and later runs inherit its most recent transform. Lanes reads computed opacity and background color at the start of a run when those properties are animated. Use a dedicated element for a Lanes transform and put authored CSS transforms and transitions on a wrapper. The adapter uses the HTML border box dimensions reported by `offsetWidth` and `offsetHeight` for clipping and writes a centered `matrix3d`. Background colors are rendered as CSS `color(srgb ...)`. Browser CSS serialization, gamut conversion, and rasterization apply at the adapter boundary.

## Sample a timeline

```ts
import { compileMotion } from '@lanes/react/core';

const compiled = compileMotion(timeline, { reducedMotion: false });
const sampler = compiled.resolve({ title: { translateY: 5 } });
const frame = sampler.sample(compiled.duration / 2);
```

`compiled.intervals` lists when each step writes which properties, grouped by target, for drawing a timeline like the demo's lane chart.

The core accepts decoded v1 JSON and validates both branches. Resolve once per baseline capture, then sample at any finite time in seconds. The sample includes only animated properties, with `scale` expanded into its three axes. Omitted baselines use the neutral transform, opacity `1`, and clear background. [Lanes JSON v1 contract](../shared/README.md)

# Motion for React

Run these commands from `react/` with Node 22.12 or later, or Node 20.19 or later on the Node 20 line.

```sh
npm ci
npm run dev
npm test
npm run build
```

`npm run dev` serves the Arrival demo. `npm test` compiles the library and runs the shared parity fixture and deterministic playback tests. `npm run build` emits the ESM library and TypeScript declarations in `dist/library/` and a static demo in `dist/demo/`. Use `npm run preview` to serve the built demo. The demo imports the same source timeline as the native demos. [Arrival timeline](../shared/arrival.motion.json)

To install a local build into another React app, pack the library from `react/` and install the resulting tarball from the app directory.

```sh
npm run build:library
npm pack
cd /path/to/react-app
npm install /path/to/motion/react/motion-project-react-0.1.0.tgz
```

## Play a timeline in React

```tsx
import { useMotion } from '@motion-project/react';

const timeline = {
  version: 1,
  nodes: [{
    type: 'track',
    target: 'title',
    steps: [{ duration: 0.35, effects: [{ property: 'translateY', from: 20, to: 0 }] }],
  }],
};

export function Example() {
  const motion = useMotion(timeline);

  return (
    <>
      <h1 ref={motion.target('title')}>Arrival confirmed</h1>
      <button onClick={motion.play}>Play</button>
      <button onClick={motion.pause}>Pause</button>
      <button onClick={() => motion.seek(0.25)}>Seek to 0.25 seconds</button>
      <button onClick={motion.backward.play}>Backward</button>
    </>
  );
}
```

Each effect-bearing ID needs one mounted HTML element. `motion.target(id)` returns the same ref on every render, so you can use it in a list. Play from a button handler or a layout effect in the component that owns the hook.

`motion.play()` starts or resumes forward playback. Use `motion.backward.play()` to play from the same position toward zero and `motion.restart()` for a Replay button. Forward play at the end starts from zero. Backward play at zero starts at the end of a finite timeline or at the first repeat boundary for an infinite timeline.

`motion.seek(seconds)` applies the requested frame immediately and keeps playback running or paused. Read `currentTime`, `duration`, and `isPlaying` when rendering controls. The Arrival demo polls these values only while its playback panel is open. The getters do not trigger React renders.

Pass `onComplete` to receive `'finished'`, `'cancelled'` from an explicit `motion.cancel()`, or `'targetLost'` when an active target disappears. The hook unmounts silently. Document, repeat count, and reduced-motion changes select a new timeline on the next play or seek. Playback defaults to the OS reduced-motion preference and one iteration. Pass `reducedMotion` to override the preference or `repeating` as a positive integer or `'forever'`.

## Low-level API

`MotionPlayer`, `useMotionPlayer`, and `useMotionTarget` remain available. The low-level `player.play(document, options)` rejects concurrent playback. To migrate a scene, replace the player and per-target hooks with `useMotion(document, options)` and use `motion.target(id)` for each ref.
For seekable playback with the low-level player, call `player.prepare(document, options)` after binding targets. Then use `resume()`, `resume('backward')`, `pause()`, and `seek(seconds)`.

Each registration starts with an identity logical transform, and later runs inherit its most recent transform. Motion reads computed opacity and background color at the start of a run when those properties are animated. Use a dedicated element for a Motion transform and put authored CSS transforms and transitions on a wrapper. The adapter uses the HTML border box dimensions reported by `offsetWidth` and `offsetHeight` for clipping and writes a centered `matrix3d`. Background colors are rendered as CSS `color(srgb ...)`. Browser CSS serialization, gamut conversion, and rasterization apply at the adapter boundary.

## Sample a timeline

```ts
import { compileMotion } from '@motion-project/react/core';

const compiled = compileMotion(timeline, { reducedMotion: false });
const sampler = compiled.resolve({ title: { translateY: 5 } });
const frame = sampler.sample(compiled.duration / 2);
```

The core accepts decoded v1 JSON and validates both branches. Resolve once per baseline capture, then sample at any finite time in seconds. The sample includes only animated properties, with `scale` expanded into its three axes. Omitted baselines use the neutral transform, opacity `1`, and clear background. [Motion JSON v1 contract](../shared/README.md)

# Motion Studio

Motion Studio authors Motion JSON v1 with a standalone React editor and a local Figma Design importer. The repository includes the Motion core and Arrival example required to build and test Studio.

## Code map

- `src/main.tsx` owns the editing session, project state, and export controls. `Canvas.tsx`, `TimelineEditor.tsx`, and `Inspector.tsx` implement its editor panels. `src/timeline.ts` contains the timeline tree and layout logic.
- `src/project.ts` loads files, matches scene layers, and generates Motion tracks from two poses. `src/scene.ts` defines the Studio scene model used by both entry points.
- `src/history.ts` records project edits for undo and redo. `src/draft.ts` saves the active browser draft in IndexedDB.
- `src/localization.ts` holds the shared English, Korean, and Japanese messages for the editor and Figma importer. `src/LocaleProvider.tsx` applies the web locale and stores the language preference.
- `src/ContextMenu.tsx` handles keyboard navigation, focus, and placement for the canvas, layer, and timeline context menus.
- `src/playhead.ts` models the clock and seek behavior. `src/usePlayhead.ts` drives it with browser animation frames.
- `figma/main.ts` captures the selection using the Figma Plugin API. `figma/ui.ts` handles the iframe and local file download. `scripts/build-figma.mjs` builds the standalone development manifest and bundles.
- `vendor/motion/` contains the upstream Motion core for validation, sampling, and projection. It also contains the Arrival example and a record of the upstream revision. [Motion source revision](vendor/motion/UPSTREAM.md)

## Behavior to preserve

- Keep scene and Studio metadata in the editor file formats. Motion exports must load directly on iOS, Android, and React. Keep the target IDs stable and validate both motion branches through the pinned runtime.
- Translate user interface text and diagnostics without changing imported layer names or portable Motion fields and values.
- Use the same compiled sampler and baselines for forward play, reverse play, and seek. Hold the playhead when paused. A running seek keeps direction and reanchors elapsed time at the requested position.
- Keep timeline display offsets aligned with the runtime's half-open intervals and serial, parallel, and stagger timing. Changes to timing or projection belong in the Motion runtime.
- Commit one history entry per canvas drag or clip trim. Validate resized clips against the portable runtime before committing.
- Keep Figma capture local. Edit temporary copies only and clean them up on success or failure. Expose unsupported or ambiguous changes before generating tracks.

## Validation

Run `npm run typecheck`, `npm test`, and `npm run build`. Run `npm run test:parity` with Swift 6, JDK 17, and a local `project-c` checkout for changes to file output or transition generation. The command uses `../project-c` by default and accepts an override via `MOTION_SOURCE`. Smoke-test interactive changes in a browser. Verify Figma integration in Figma Desktop and iOS playback in an Xcode Simulator. Report platform-specific checks separately from Linux runtime tests.

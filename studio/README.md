# Lanes Studio

> [!NOTE]
> Lanes Studio is a work in progress. Its editor, project format, and Figma importer may change, and some workflows are incomplete. The Lanes runtimes and the Lanes JSON v1 contract do not depend on it.

Lanes Studio is a browser editor for [Lanes](../README.md), the shared animation runtime for iOS, Android, and React. Build a timeline in the browser or start from a Figma design. Preview both motion variants and export one Lanes JSON v1 file for all three platforms.

## Run locally

Use Node 22.12 or later, or Node 20.19 or later from the 20.x line. Studio imports the Lanes core from [`react/src`](../react/src) and the Arrival example from [`shared`](../shared) in this repository.

```sh
npm ci
npm run dev
```

Vite prints the editor URL. Lanes Studio restores the active draft from the same browser and origin. Arrival opens when that browser has no draft.

The web editor and Figma importer support English, 한국어, and 日本語. They use the browser's preferred supported language on first open. The language selector remembers your choice in each app. Imported names, target IDs, and Lanes JSON keep their original values.

## Edit an animation

<!-- GIF: editing Arrival by trimming a block, previewing, and exporting JSON. Uncomment after adding docs/media/studio.gif.
<p align="center"><img src="../docs/media/studio.gif" width="960" alt="Editing the Arrival timeline in Lanes Studio"></p>
-->

1. Start a blank project from the project menu or drop a Studio project, Figma scene, Lanes JSON, or image into the editor. Lanes JSON by itself opens with placeholder layers for its targets.
2. In **Start**, drag layers to place them. Use the layer panel to search, duplicate, and reorder them. Select a layer and open **Motion presets** to append a fade, slide, pop, pulse, or spin to the active branch.
3. Drag the right handle of a timeline block to adjust its duration. **Snap trim** snaps a drag to 50 ms and Alt bypasses snapping. Use the timeline zoom controls for short blocks. Select a block to edit or duplicate its step in the inspector. Use **Structure** to edit nested serial, parallel, and stagger groups.
4. To generate a transition from poses, select **End** to duplicate the start state, adjust the second pose, then choose **Generate transition**. Confirm ambiguous matches or exclude unsupported changes in the dialog.
5. Preview with forward play, reverse play, pause, or by scrubbing the ruler. Enter seconds beside the playback buttons to seek precisely. Press **J**, **K**, or **L** to reverse, pause, or play forward. Open the keyboard icon for the full list.
6. Use the undo and redo buttons to recover edits. The editor saves the active draft locally. Use **Save project** to download `*.lanes-project.json` with the scene and timeline, and **Export JSON** to download `*.lanes.json` for the apps.

Right-click a layer, an empty canvas area, a clip, or a timeline group for actions specific to that target. Add layers at the pointer, apply a motion preset, or add effects to a clip. A focused layer or timeline control also opens its menu with **Shift+F10**. Use the layer's ellipsis button on touch screens.

Bind each exported lane target ID to its view using the [iOS](../ios/README.md#play-a-json-timeline), [Android](../android/README.md), and [React](../react/README.md#play-a-timeline-in-react) Lanes APIs. Use matching target geometry and initial properties for consistent results when a step inherits its start value. Timeline values use seconds, radians, and logical display units.

## Bring in Figma designs

<!-- GIF: selecting two frames in Figma, preparing the scene, and generating the transition in Studio. Uncomment after adding docs/media/figma-import.gif.
<p align="center"><img src="../docs/media/figma-import.gif" width="960" alt="Importing two Figma frames and generating a transition in Lanes Studio"></p>
-->

Build the plugin and import `dist/figma/manifest.json` in Figma Desktop using **Plugins → Development → Import plugin from manifest**. Set `FIGMA_PLUGIN_ID` to your Figma-assigned development ID when configuring a plugin identity for distribution.

```sh
npm run build:figma
```

In a Figma Design file with edit access, select one frame or two equal-sized frames, individual component variants, or component instances. Open **Lanes Studio Importer**, choose the start and end frames, and select **Prepare scene** and **Download scene**. Open the resulting `*.lanes-scene.json` in Lanes Studio. The plugin captures only the selected frames and works locally. For layer previews it creates temporary off-canvas copies, renders them, and cleans them up.

Each direct child is one target. Simple rectangles retain their fill and corner radius. The other supported layers use fixed PNG artwork. Use the same solid or transparent root background in both states. Frame ancestry, prototype interactions, masks, blend modes, content changes, and resizing that requires a new bitmap are outside the automatic transition workflow.

## Verify and build

```sh
npm test
npm run typecheck
npm run build
npm run preview
```

The static browser build is in `dist/web`. The development plugin is in `dist/figma`.

Run `npm run test:parity` with Swift 6 and JDK 17 to compare editor exports across Swift, Android JVM, and React. It builds the Swift and Android runtimes from this repository. Set `MOTION_SOURCE` to compare against a different checkout of the repository root. The test checks the standard and reduced branches at the start, midpoint, and end. Use Figma Desktop to smoke-test the plugin and an iOS Simulator to smoke-test native playback with an exported file.

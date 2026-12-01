# Motion Studio

Motion Studio is a browser editor for [Motion](https://github.com/seu0313/project-c), the shared animation runtime for iOS, Android, and React. Build a timeline in the browser or start from a Figma design. Preview both motion variants and export one Motion JSON v1 file for all three platforms.

## Run locally

Use Node 22.12 or later, or Node 20.19 or later from the 20.x line. Motion Studio includes the Motion core and Arrival example it needs to install, type-check, and build. [Motion source revision](vendor/motion/UPSTREAM.md)

```sh
npm ci
npm run dev
```

Vite prints the editor URL. The Arrival example opens with both standard and reduced-motion timelines.

## Edit an animation

1. Use the project menu to start a blank project, or use **Open file** to load a Studio project, Figma scene, or Motion JSON. Opening Motion JSON by itself creates placeholder layers for its targets.
2. Add layers and edit their baseline layout in **Start**. Select **End** to duplicate the start state, edit the second pose, and generate a 300 ms transition into the selected motion variant. The match dialog shows ambiguous and unsupported changes. Resolve the matches or explicitly exclude those layers.
3. Add tracks and groups from the timeline toolbar. Use **Structure** to select nested serial, parallel, and stagger groups. Select a timeline block to edit the step duration, easing, and effects. A step with no effects is a hold.
4. Preview with forward play, reverse play, pause, or by scrubbing the ruler. The playback buttons start from the playhead and wrap at the corresponding end. A seek applies the requested frame immediately and preserves playback state and direction. Use the focused seek control with Left, Right, Home, and End. Space toggles playback while focus is outside a control.
5. Use **Save project** to download `*.motion-project.json` with the editable scene and timeline. Use **Export JSON** to download `*.motion.json` for the apps.

Bind each exported track target ID to its view using the [iOS](https://github.com/seu0313/project-c#one-timeline-across-platforms), [Android](https://github.com/seu0313/project-c/tree/develop/android#play-on-android), and [React](https://github.com/seu0313/project-c/tree/develop/react#play-a-timeline-in-react) Motion APIs. Use matching target geometry and initial properties for consistent results when a step inherits its start value. Timeline values use seconds, radians, and logical display units.

## Bring in Figma designs

Build the plugin and import `dist/figma/manifest.json` in Figma Desktop using **Plugins → Development → Import plugin from manifest**. Set `FIGMA_PLUGIN_ID` to your Figma-assigned development ID when configuring a plugin identity for distribution.

```sh
npm run build:figma
```

In a Figma Design file with edit access, select one frame or two equal-sized frames, individual component variants, or component instances. Open **Motion Studio Importer**, choose the start and end frames, and select **Prepare scene** and **Download scene**. Open the resulting `*.motion-scene.json` in Motion Studio. The plugin captures only the selected frames and works locally. For layer previews it creates temporary off-canvas copies, renders them, and cleans them up.

Each direct child is one target. Simple rectangles retain their fill and corner radius. The other supported layers use fixed PNG artwork. Use the same solid or transparent root background in both states. Frame ancestry, prototype interactions, masks, blend modes, content changes, and resizing that requires a new bitmap are outside the automatic transition workflow.

## Verify and build

```sh
npm test
npm run typecheck
npm run build
npm run preview
```

The static browser build is in `dist/web`. The development plugin is in `dist/figma`.

Run `npm run test:parity` with Swift 6 and JDK 17 to compare editor exports across Swift, Android JVM, and React. It reads the native runtimes from a local `../project-c` checkout. Set `MOTION_SOURCE` to use a different checkout. The test checks the standard and reduced branches at the start, midpoint, and end. Use Figma Desktop to smoke-test the plugin and an iOS Simulator to smoke-test native playback with an exported file.

# Lanes

[![CI](https://github.com/seu0313/project-c/actions/workflows/ci.yml/badge.svg)](https://github.com/seu0313/project-c/actions/workflows/ci.yml)

Lanes is a declarative animation library for iOS, Android, and React. Define a timeline once in [Lanes JSON](shared/README.md), or author it in [Lanes Studio](studio/README.md), and bind its target IDs to SwiftUI or UIKit views, Android views, or React elements. The Swift package also provides a native result-builder DSL.

## One timeline across platforms

The **Arrival** demo reads [the same timeline file](shared/arrival.lanes.json) on each platform. It lifts and tilts the pass, then springs the badge, title, details, and replay button into place. The file also defines an opacity-only sequence for Reduce Motion.

| Platform | Run Arrival | Library usage |
| --- | --- | --- |
| iOS | Open [LanesDemo.xcodeproj](ios/Demo/LanesDemo.xcodeproj) in Xcode 16+, run the **LanesDemo** scheme, and select **Arrival**. | See [iOS](ios/README.md). |
| Android | Open [android](android) as a Gradle project in Android Studio and run the demo module. | See [Android](android/README.md). |
| React | In [react](react), run `npm ci` and `npm run dev`. | See [React](react/README.md). |

The runtimes use seconds, radians, and logical display units. Shared tests compare sampled properties across platforms. The view layout, fonts, and accessibility settings come from each host app.

The Arrival demos on all three platforms provide play, pause, backward playback, and a slider that seeks in seconds.

## Repository

| Directory | Contents |
| --- | --- |
| [ios](ios) | Swift package sources, XCTest suite, and the LanesDemo app. [Package.swift](Package.swift) stays at the root. |
| [android](android) | Kotlin core, Android View adapter, and native demo. |
| [react](react) | TypeScript core, `useMotion` hook, and web demo. |
| [studio](studio) | Lanes Studio, the browser editor and Figma importer. |
| [shared](shared) | Lanes JSON v1 contract, the Arrival timeline, and the parity fixture. |

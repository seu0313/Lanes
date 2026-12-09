# Lanes JSON v1

Author a timeline once and bind the same target IDs to native views or DOM elements on each platform. [Arrival](arrival.lanes.json) is the complete example used by all three demos.

```json
{
  "version": 1,
  "nodes": [
    {
      "type": "lane",
      "target": "title",
      "steps": [
        {
          "duration": 0.45,
          "easing": { "type": "spring", "dampingRatio": 0.72, "stiffness": 150 },
          "effects": [
            { "property": "translateY", "from": 24, "to": 0 },
            { "property": "opacity", "from": 0, "to": 1 }
          ]
        }
      ]
    }
  ]
}
```

## Structure

| Object | Fields and behavior |
| --- | --- |
| Document | `version` is `1`. `nodes` run in sequence. Optional `reducedMotionNodes` is another sequence selected when the host requests reduced motion. |
| Lane | `type: "lane"`, a nonempty string `target`, and `steps` in sequence. An optional positive integer `playCount` plays the steps that many times in a row and defaults to `1`. Each iteration starts from the values before the lane unless a step sets `from`, an exact iteration boundary samples as the start of the next iteration, and the lane writes its properties until the last iteration ends. An ID may appear in several lanes. |
| Group | `type: "serial"` starts each child after the previous child ends. `type: "parallel"` starts them together. Both have `children`. |
| Stagger | `type: "stagger"`, `children`, and a finite nonnegative `delay` in seconds. Child index × delay determines its start. The group ends when all children have finished. |
| Step | A positive finite `duration` in seconds, an optional `easing` object, and `effects` applied together. Use an empty array for a timed hold. |
| Effect | `property`, optional `from`, and required `to`. Omit `from` to inherit the previous endpoint for that property, or its captured baseline on first use. |

Each property's intervals are half-open. A step may start at a previous step's end, and overlaps on the same target and property are errors. For grouping purposes, `scale` writes all three scale axes.

Both sequences are validated before playback. Optional fields may be omitted or set to `null`. Unrecognized object keys are ignored.

A property keeps its baseline until its first step starts. To keep an element hidden before a staggered reveal, put an explicit opacity hold at the start of the timeline, as Arrival does. Completion and repeat count are playback options set by the host.

## Effects

| Properties | Values |
| --- | --- |
| `translateX`, `translateY`, `translateZ` | Logical units. One unit is one point on iOS, one dp on Android, or one CSS pixel on the web. |
| `scale`, `scaleX`, `scaleY`, `scaleZ` | Scale factors. The neutral value is `1`. |
| `rotateX`, `rotateY`, `rotateZ` | Radians. Positive X points right, positive Y down, and positive Z toward the viewer. |
| `opacity` | A number in `0...1`. |
| `backgroundColor` | An object with sRGB `red`, `green`, `blue` and linear `alpha` in `0...1`. Interpolation uses premultiplied linear sRGB. |

Transforms apply centered X, Y, and Z rotations, then scale and translation, then perspective with a depth of 800 logical units. For equivalent output, use the same target geometry and initial values on each platform. Start a property with an explicit `from` when a sequence must be independent of the view's prior state.

## Easing

Provide an object with a `type` of `linear`, `ease`, `easeIn`, `easeOut`, or `easeInOut`. The default is `linear`. Custom `cubicBezier` easing takes `x1`, `y1`, `x2`, and `y2`, with each X coordinate in `0...1`. The `spring` easing takes a finite nonnegative `dampingRatio` and finite positive `stiffness` in seconds⁻² for unit mass and zero initial velocity. Spring samples may overshoot a transform endpoint. For opacity and color the progress stays within the endpoint range. Each step reaches its exact endpoint at its declared duration.

[The parity fixture](parity.lanes.json) and [its expected samples](parity.expected.json) are exercised by all three runtime test suites.

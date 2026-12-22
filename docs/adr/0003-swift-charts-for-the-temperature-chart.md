# 3. Swift Charts for the temperature chart

Status: accepted, 2026-12-22

## Context

The detail screen needs a line chart of the last hour with the 2 to 8 degrees C band shaded, readings outside
the band marked, and an accessibility story.

## Options

- A third-party chart library: more features than needed, a dependency to track, and each one brings its own
  accessibility behaviour.
- Draw it with `Canvas` or `Path`: full control and trivially testable geometry, but axes, grid, selection and
  VoiceOver all become my code.
- **Swift Charts** (platform): `AreaMark` for the band, `RuleMark` for its edges, `LineMark` and `PointMark` for
  the data, axes and Dynamic Type for free.

## Decision

Swift Charts. The band is an `AreaMark` with `yStart: 2` and `yEnd: 8` over the plotted time span, with dashed
`RuleMark`s on both edges and text labels. Points outside the band get a diamond `PointMark`, so the signal is
shape and caption as well as colour. All numbers the chart needs (y domain, tick times, excursion start,
extremes, spoken summary) are computed in `TemperatureSeries` inside the package and unit tested; the view only
maps them to marks.

Accessibility: the chart is collapsed into one VoiceOver element whose label is "Temperature chart, last 60
minutes" and whose value is the generated summary, and it also gets an `AXChartDescriptor` (title, summary, time
axis, temperature axis, data series) for the audio graph. The collapse is deliberate: left alone, Swift Charts
exposed one element per mark with labels like "22 Dec 2026 at 9:22:00 PM to 22 Dec 2026 at 9:27:00 PM", and the
shaded band as a series of its own (see `docs/findings.md`).

## Consequences

- No dependency, and the chart follows OS changes automatically.
- Chart rendering itself is not unit tested: the tests cover the data and the descriptor, and the UI test checks
  that the chart element exists with its identifier. A visual regression test would need snapshot tooling.
- The audio-graph rotor was not exercised with VoiceOver; only the element's label and value were read back
  through the accessibility tree.

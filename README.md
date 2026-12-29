# MacPulse

**Native macOS 14+ system health, telemetry, and process monitor built in Swift 6 with a modular core library and SwiftUI interface.**

*(Build artifacts under `.build/`, `build/`, and `*.app/` are excluded from version control.)*

---

## Overview

MacPulse monitors live system telemetry, groups running processes by application, analyzes system health against configurable thresholds, and surfaces actionable recommendations through both a menu-bar popover and a full macOS dashboard.

---

## Modular Architecture

```text
Sources/
├── MacPulseCore/               # Testable telemetry & analysis library (IOKit + AppKit)
│   ├── Actions/                # AppActionController
│   ├── Analysis/               # AppGrouper, HealthAnalyzer, HistoryBuffer
│   ├── Collectors/             # SystemMetricsCollector, ProcessCollector
│   └── Models/                 # SystemModels
└── MacPulseApp/                # SwiftUI presentation layer
    ├── State/                  # MonitorViewModel
    ├── Theme/                  # PulseTheme
    └── Views/                  # DashboardView, MenuBarPopoverView, LiveMetricChartView,
                                # PerformanceGridView, HealthGaugeView, AppScreenerView,
                                # RecommendationsView, CompactWidgetView, ThresholdsSettingsView
Tests/
└── MacPulseCoreTests/          # Deterministic unit tests for core telemetry & analysis
```

Additional architecture and validation notes live in `docs/ARQUITECTURA.md` and `docs/PLAN_VALIDACION.md`.

---

## Tech Stack

- **Language:** Swift 6.0
- **Platform:** macOS 14+ (`IOKit`, `AppKit`, `SwiftUI`)
- **Build & Test:** Swift Package Manager (`MacPulseCore` library + `MacPulse` executable + `MacPulseCoreTests`)

---

## Architecture & Engineering Trade-offs

- **Core Library Separated from SwiftUI (`MacPulseCore` vs `MacPulseApp`):** Isolating `IOKit` metric collection, process grouping, history buffering, and health analysis into a dedicated library target keeps polling logic clean and lets `MacPulseCoreTests` run deterministically without launching the GUI.
- **Native `IOKit` + `AppKit` vs Shell Subprocess Polling:** Calling native macOS frameworks directly avoids spawning repeated shell commands (`ps`, `top`, `vm_stat`) every second, reducing CPU overhead and battery drain for a background menu-bar app.
- **Bounded `HistoryBuffer`:** Keeping a fixed-size ring buffer for rolling telemetry charts guarantees predictable memory usage even when MacPulse stays open for days.

---

## Build & Test

```bash
swift build
swift test
```

For a release build:

```bash
swift build -c release
```

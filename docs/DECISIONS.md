# Architectural & Implementation Decisions

## 2026-12-10 — Initial project setup (Fase 0)
- **Bundle ID:** `br.dev.jeronimo.silvertape` (owner-confirmed; shared base identifier with Android `applicationId`).
- **Reference device:** iPhone 15 (non-Pro, A16, 6 GB RAM).
- **Minimum OS:** iOS 18.0; Foundation Models code will be gated with `#available(iOS 26, *)`.
- **Module split:** `FediverseKit`, `ContentKit`, and `SummarizationKit` live in `Package.swift` so they build and test fast with `swift test` on CI without requiring a Simulator. `SummarizationKit` has no networking imports.
- **Strictness:** Swift 6.0 language mode with complete strict concurrency and warnings-as-errors enabled.

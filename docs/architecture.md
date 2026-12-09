# GazeTrace architecture

```mermaid
flowchart LR
  subgraph Browser["Browser (everything privacy-sensitive stays here)"]
    CAM[Webcam frames] --> FL["MediaPipe Face Landmarker<br/>(WASM/WebGL, 478 landmarks + iris)"]
    FL --> FE["Feature extraction<br/>iris-in-eye (roll-normalised) + head pose"]
    FE --> RR["Per-user ridge regression<br/>13-point calibration, 5-point validation"]
    RR --> OE["One Euro filter + drift check"]
    OE --> REC["Recorder<br/>gaze in passage coordinates"]
    REC --> AN["Analysis pipeline<br/>median smoothing → adaptive I-DT fixations →<br/>stretch + chain line assignment → word snapping →<br/>saccade classification → metrics"]
    AN --> UI["Clinical report<br/>scanpath replay · heat map · eye-movement trace · PDF/PNG"]
    REC --> LS[(localStorage<br/>guest mode)]
  end

  subgraph Amplify["AWS Amplify Gen 3 (Basic plan, $0)"]
    CDN["Hosting: global CDN + managed firewall<br/>static Vite build, SPA fallback"]
    AUTH["Backend sign-in<br/>email + password"]
    API["Data API (PostgREST-compatible)"]
    PG[("Managed PostgreSQL<br/>reading_sessions + RLS")]
    AUTH --- API --- PG
  end

  subgraph iPhone["iPhone app (SwiftUI, on device)"]
    TD["TrueDepth camera<br/>ARKit face tracking, 60 fps"] --> RAY["Eye transforms + lookAtPoint<br/>→ gaze rays ∩ screen plane<br/>(ppi + camera offset per device)"]
    RAY --> IRR["Ridge regression (13-pt calibration,<br/>5-pt validation in degrees) + One Euro"]
    TD --> BL["Blink blend shapes<br/>blink rate · per-eye points"]
    IRR --> IREC["Recorder (passage coordinates)"]
    BL --> IREC
    IREC --> KIT["GazeTraceKit<br/>Swift port of the analysis pipeline"]
    KIT --> IUI["Report: scanpath · heat map · metrics<br/>PDF / PNG / JSON (web schema)"]
    IREC --> DOCS[(Documents/Sessions<br/>guest mode)]
  end

  GH["GitHub repo"] -- "aws amplifygen3 deploy / git push" --> CDN
  CDN -- "backend-config.json (URL + publishable key)" --> iPhone
  IUI -- "signed-in save: /auth (Better Auth) + /rest (JWT, RLS)" --> API
  IUI -. "JSON export → web History import" .-> UI
  CDN -- "index.html + JS" --> Browser
  UI -- "signed-in save (JWT, owner-only RLS)" --> API
  UI -- "sign in / sign up" --> AUTH
```

**Data flow.** Video frames never leave the device (browser or iPhone). Only derived gaze samples (timestamp, x, y, valid), the word layout and the calibration quality are saved — in `localStorage` for guests, or in Postgres (through the Amplify Data API) for signed-in users. Every row is owner-only through row level security (`migrations/*_create_reading_sessions.sql`).

## Analysis pipeline (src/analysis)

| Stage | File | Method |
|---|---|---|
| Noise estimate + smoothing | `fixations.ts` | median absolute successive difference → running median (3/7/9 samples) |
| Fixations | `fixations.ts` | I-DT (Salvucci & Goldberg 2000) with dispersion adapted to measured noise, blink gap splitting, fragment merging; I-VT kept as a cross-check |
| Vertical drift correction | `snapping.ts` | "stretch": grid-search offset + scale that best fit fixations to line centres (cf. Carr et al. 2022, *Algorithms for the automated correction of vertical drift in eye-tracking data*) |
| Line assignment | `snapping.ts` | "chain": runs of fixations moving along a line are assigned together, so one noisy fixation can't hop lines |
| Word snapping | `snapping.ts` | nearest word box on the assigned line (horizontal distance), off-text if too far |
| Events | `analyze.ts` | progressive, refixation, within-line regression, look-back to earlier line, return sweep, line skip, off-text; skipped words |
| Metrics | `analyze.ts` | WPM, fixations/100 words, mean/median fixation duration, regression rate, return sweeps, skip rate, words per saccade |
| Plain-language summary | `summary.ts` | rule-based, offline, compared to coarse adult reference ranges |

`simulate.ts` generates realistic synthetic readers (fixation durations, skipping of short words, regressions, return-sweep undershoot, blinks, webcam noise, vertical drift, and a scripted look-back) for tests and the no-webcam demo.


## iPhone app (ios/)

`ios/GazeTraceKit` is a dependency-free Swift package with the same pipeline as `src/analysis` and `src/gaze`. Its 22 XCTests mirror the web tests. The Swift suite also writes `ios/fixtures/ios-session.json`, and `src/lib/session.test.ts` checks that the TypeScript pipeline gets identical fixations, return sweeps, regressions and WPM from that file. The app (`ios/GazeTrace`) talks to the same Amplify Gen 3 backend over HTTPS: `POST /auth/sign-in/email` (session cookie), `GET /auth/token` (short-lived JWT), and `POST/GET/DELETE /rest/reading_sessions` with the publishable `apikey` and the Bearer JWT, so owner-only RLS applies exactly as on the web. Migration `*_allow_ios_sources.sql` adds the `truedepth` and `touch` sources.

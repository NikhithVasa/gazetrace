# GazeTrace 👁️📖

**A clinical-style reading eye-movement test that runs in your browser with just a webcam.**
Read a short paragraph; GazeTrace tracks your eyes and replays every fixation, saccade, return sweep and look-back on the text, word by word, with a clinical-style report.

> Built for the **AWS Amplify “Amplify Your Ideas” competition** · Category: **Social Good** (#social-good) · Deployed on **AWS Amplify Gen 3** (Basic plan, $0/month).

- **Live app:** https://gazetrace.amplify.app (preview environment: https://preview-n3ee--gazetrace.amplify.app)
- **Demo video:** _<add YouTube link>_
- **Article:** _<add AWS Builder Center link>_

| Scanpath replay | Eye-movement recording | Calibration check |
|---|---|---|
| ![Scanpath](docs/screenshots/04-scanpath-complete.png) | ![Trace](docs/screenshots/05-eye-movement-recording.png) | ![Validation](docs/screenshots/08-validation-result.png) |

## Why

At an eye exam, a reading test with an infrared tracker shows exactly where your eyes went: each stop on a word, each jump forward, the sweep back to the next line, and the moment you jumped back up to re-read. Those patterns (many fixations, frequent regressions, losing the line) are among the signs specialists look at for reading difficulties such as dyslexia or binocular vision problems. Clinical trackers cost thousands of dollars and live in specialist offices. GazeTrace gives parents, teachers and adults a free first look, on any laptop, so they know when to ask a professional.

**GazeTrace is not a medical device and does not diagnose anything.** Webcam tracking is typically accurate to about 1.5–4° of visual angle, versus about 0.5° for clinical infrared trackers.

## Features

- **No-install webcam eye tracking:** MediaPipe Face Landmarker (iris landmarks) on device, roll-normalised iris-in-eye features plus head pose (head-pose compensation is learned by the regression), per-user ridge regression, One Euro filtering, and a drift check before reading.
- **13-point calibration + 5-point validation**, reporting accuracy in px and degrees (viewing distance estimated from iris size), precision, and a quality rating; recalibrate any time.
- **Reading test:** large, widely spaced type; four original passages (Grade 2, 5, 8, Adult) with comprehension questions, or paste your own text. Every word is a DOM span with a measured box.
- **Word-level analysis:** adaptive I-DT fixations, drift-corrected line assignment (stretch + chain), word snapping, regressions within a line, look-backs to earlier lines, return sweeps and skipped words.
- **Clinical-style report:** animated scanpath replay (numbered fixation circles sized by duration, direction arrowheads, regressions in red, look-backs in orange, dashed return sweeps), a word dwell heat map, a Visagraph-style eye-movement recording chart, per-line and per-word tables, reading metrics against adult reference ranges, a plain-language summary, and PDF / PNG / JSON export.
- **Accounts and history (Amplify Gen 3 backend):** email sign-in, sessions stored in managed Postgres behind owner-only row level security. **Guest mode** works with no account and no backend (localStorage).
- **iPhone companion app with the TrueDepth (Face ID) camera** ([ios/](ios/README.md)): native SwiftUI + ARKit face tracking at 60 fps, per-eye gaze rays intersected with the screen plane, a 13-point personal calibration with validation in degrees, blink rate and binocular metrics, a distance guide, and the same passages, analysis (Swift port, cross-checked against the TypeScript pipeline in tests) and report. Optional sign-in to the same account, so iPhone sessions show up in web History. JSON exports open in the web report (**History → Open a session file**). *Built and tested in CI, but the ARKit path has not yet been run on a physical iPhone.*
- **Demo replay** (`/demo`): a simulated reader with webcam-level noise run through the same pipeline, so judges can see a full report without a webcam. **Mouse simulation mode** (`/test?mode=mouse`) runs the whole flow without a camera.

## Tech

React 19 + TypeScript + Vite · `@mediapipe/tasks-vision` · AWS Amplify Gen 3 (`amplify.jsonc`, `aws amplifygen3`): Hosting, backend sign-in, Data API and PostgreSQL via `@aws-amplifygen3/backend-client-js` · Vitest · Playwright (screenshots) · html-to-image + jsPDF.

See [docs/architecture.md](docs/architecture.md) for the diagram and the analysis pipeline.

```
amplify.jsonc                 Amplify Gen 3 app config (deploy, SPA fallback, backend auth)
migrations/                   Postgres schema: reading_sessions + grants + RLS policies
src/analysis/                 fixations, drift correction, snapping, events, metrics, simulator (+ tests)
src/gaze/                     MediaPipe engine, features, ridge model, One Euro filter (+ tests)
src/components/               calibration, validation, reading stage, scanpath, trace, report
src/pages/                    Home, TestFlow, Results, Demo, History
src/lib/                      Amplify backend client, storage (local + cloud), export, demo
scripts/screenshots.mjs       headless-Chrome screenshots of every view
ios/                          native iPhone app (SwiftUI + ARKit TrueDepth) and GazeTraceKit Swift package (+ XCTests)
.github/workflows/            CI: web tests + build; iOS XCTests on the Simulator + app builds (macos-latest)
docs/                         architecture, article draft, video script, Agent Toolkit log
```

## iPhone app

| iPhone: start | iPhone: demo report (scanpath) | iPhone: history | iPhone: account |
|---|---|---|---|
| ![iOS start](docs/screenshots/ios-sim-test.png) | ![iOS demo](docs/screenshots/ios-sim-demo.png) | ![iOS history](docs/screenshots/ios-sim-history.png) | ![iOS account](docs/screenshots/ios-sim-account.png) |

Simulator captures from CI (no TrueDepth on the Simulator, so the start screen offers touch simulation).

See **[ios/README.md](ios/README.md)** for installing on your own iPhone with Xcode and a free Apple ID (Personal Team), and the TestFlight path.
CI: [![iOS](https://github.com/NikhithVasa/gazetrace/actions/workflows/ios.yml/badge.svg)](https://github.com/NikhithVasa/gazetrace/actions/workflows/ios.yml) [![Web](https://github.com/NikhithVasa/gazetrace/actions/workflows/web.yml/badge.svg)](https://github.com/NikhithVasa/gazetrace/actions/workflows/web.yml)

## Run locally

Requires Node.js 22.12+.

```bash
npm ci
npm run dev        # http://localhost:5173 — guest mode (no backend needed)
npm test           # analysis + calibration unit tests (synthetic gaze data)
npm run build      # type-check + production build into dist/
```

Local full stack (needs Docker or Finch, no AWS credentials):

```bash
aws amplifygen3 local run   # starts local Postgres + auth + Data API, applies migrations, starts Vite with the backend env vars
```

## Deploy to AWS Amplify Gen 3 (free Basic plan)

Built with the AWS Agent Toolkit **aws-amplify** skill (`aws agent-toolkit add-skill --skill-name aws-amplify`); see [docs/agent-toolkit-proof.md](docs/agent-toolkit-proof.md).

1. Install or update the AWS CLI v2 (the `amplifygen3` commands ship in it) and sign in: `aws login`.
2. Check the credentials: `aws amplifygen3 app list`.
3. From this folder, create the app (reads the existing `amplify.jsonc`): `aws amplifygen3 create` (optionally `--git .` to connect this GitHub repo for push-to-deploy).
4. Deploy to the preview environment: `aws amplifygen3 deploy`. It builds with `npm ci && npm run build`, applies `migrations/`, and prints the URL. Open it, run the demo, sign up, and save a session.
5. When the preview works, promote to production: `aws amplifygen3 deploy -e production`.

The build gets `AMPLIFY_BACKEND_URL` and `AMPLIFY_BACKEND_PUBLISHABLE_KEY` automatically; `vite.config.ts` inlines them for the browser (the publishable key only grants the `anon` role; RLS protects the rows).

**Cost:** $0. Static hosting, the Postgres backend, sign-in and the Data API all fit the Basic plan allowances (100 GB transfer, 1M requests, 100 BCU-hours and 1 GB storage per backend). No Bedrock or other billable service is used; the plain-language summary is rule-based and runs in the browser. Note: on Basic, a backend none of whose branches is used for 7 days is paused. The site, demo and guest-mode test keep working (they need no backend), but sign-in and cloud history stop until `aws amplifygen3 backend resume`. Use the deployed app at least weekly while it is being judged, and check `aws amplifygen3 app get --app gazetrace` before the judging window.

## Privacy

Video is processed in the browser and never uploaded or stored. Only gaze coordinates, the word layout and metrics are saved, and only to your own account when you sign in.

## License

[MIT](LICENSE) © 2026 Nikhith Vasa

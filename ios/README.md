# GazeTrace for iPhone (TrueDepth / Face ID camera)

A native SwiftUI companion to the [GazeTrace web app](https://gazetrace.amplify.app). It runs the same reading eye-movement test with the iPhone's **TrueDepth (Face ID) camera** through ARKit face tracking. Safari can't use that camera, which is why this is a native app.

> **Status: honest disclaimer.** The app builds in CI for the iOS Simulator and for iPhone hardware, and the analysis library passes its XCTests. The **ARKit tracking path has not been run on a physical iPhone yet**, because it was written on a machine without a device. Expect to tune the calibration timing and filter constants after the first real session. The touch-simulation mode and the Demo tab run on the Simulator.

## What it does

| Step | Details |
|---|---|
| Face tracking | `ARFaceTrackingConfiguration` with the highest-fps video format the device offers (60 fps on current iPhones), one face, no light estimation |
| Gaze rays | For each frame, the left and right eye transforms (`ARFaceAnchor.leftEyeTransform` / `rightEyeTransform`) and the face's `lookAtPoint` are moved into the camera's interface-oriented space with `ARCamera.viewMatrix(for:)` and intersected with the screen plane (z = 0). Metres are converted to points using the screen's physical pixel density and the camera's offset from the display, which depends on the device and the orientation (`Tracking/DeviceProfile.swift`) |
| Personal calibration | 13 dots (the same pattern as the web app). Ridge regression maps features (the geometric hit point plus its quadratic terms, the lookAt hit, eye-to-screen distance, and head yaw/pitch) to screen points, which absorbs each person's kappa angle and any axis conventions |
| Validation | 5 held-out dots report accuracy in **points and degrees** of visual angle (from the measured eye distance), plus precision. The model is then refit on all 18 points (regression correction) for reading |
| Smoothing | One Euro filter (Casiez et al. 2012) on the calibrated gaze |
| Blinks | `eyeBlinkLeft` / `eyeBlinkRight` blend shapes above 0.5 mark samples invalid. Closures of 50–600 ms count as blinks, giving the blink rate |
| Binocular | Each eye's own ray goes through the calibration, which gives per-eye points, mean disparity, and per-eye noise |
| Distance guide | Live eye-to-screen distance with "move closer / move farther" (ideal 25–45 cm) |
| Reading | The same 4 passages and comprehension questions as the web app (generated from `src/data/passages.ts` by `scripts/gen-passages.mjs`). Text is laid out word by word to fit one screen, so every word's bounding box is exact |
| Analysis | `GazeTraceKit`, a Swift port of the web pipeline: median smoothing, adaptive I-DT fixations, stretch and chain drift correction, word snapping, saccade classification and metrics |
| Report | Animated scanpath replay (numbered circles sized by duration, arrows coloured by saccade type, regressions red, look-backs orange), a dwell heat map, metrics against adult reference ranges, a plain-language summary, TrueDepth extras, and share/export as **PDF, PNG and JSON** |
| Orientation | Portrait and landscape. Calibration is tied to the orientation it was done in, so rotating during a test asks you to recalibrate |
| No TrueDepth? | Devices without Face ID (and the Simulator) show a clear message and offer **touch simulation**: trace the words with a finger and get the same report |

### Same data as the web app

- **JSON export** uses the web session schema (`src/lib/session.ts`). On the web app, go to **History → Open a session file** to open an iPhone export in the full web report. iOS-only data (per-eye samples, blinks, frame rate) is stored under an extra `ios` key that the web report displays.
- **Optional sign-in** uses the same Amplify Gen 3 backend and account. Sessions saved on the iPhone show up in the web **History**, and the reverse works too. **Guest mode** works fully offline.
- The parity is tested: the Swift tests write `ios/fixtures/ios-session.json`, and the web test suite (`src/lib/session.test.ts`) opens it and checks that the TypeScript pipeline produces **exactly** the same fixation count, return sweeps, regressions and WPM as the Swift pipeline.

### Privacy

Camera frames are processed in memory by ARKit on the iPhone. They are never recorded, stored or uploaded. Only gaze coordinates, word boxes and metrics are saved. They stay on the phone (Documents/Sessions, also visible in the Files app) unless you sign in or share a report. The camera permission string in `Info.plist` says this.

### No secrets in the repo

The app ships with only the public site URL. At first launch it fetches `https://gazetrace.amplify.app/backend-config.json` (written by the web build) to learn the backend URL and **publishable** key. Both are already public in the web bundle, the publishable key only grants the `anon` role, and row-level security protects every row.

## Install on your iPhone (free Apple ID, no paid developer account)

You need a Mac with **Xcode 16 or later** and an iPhone with Face ID (iPhone X or later, not SE) on **iOS 17+**.

1. Install the tools:
   ```bash
   xcode-select --install          # if you've never used Xcode's command-line tools
   brew install xcodegen
   ```
2. Get the code and generate the Xcode project:
   ```bash
   git clone https://github.com/NikhithVasa/gazetrace.git
   cd gazetrace/ios
   xcodegen generate
   open GazeTrace.xcodeproj
   ```
3. In Xcode, open **Settings → Accounts** and add your Apple ID. A free account creates a **Personal Team**.
4. Select the **GazeTrace** target, open **Signing & Capabilities**, set **Team** to *Your Name (Personal Team)*, and leave "Automatically manage signing" on. If Xcode says the bundle ID is taken, change it to something unique, such as `com.yourname.gazetrace`.
5. Connect the iPhone with a cable and unlock it. On the iPhone, turn on **Settings → Privacy & Security → Developer Mode** and restart when asked (this is needed once).
6. Pick your iPhone as the run destination in Xcode's toolbar and press **Run (⌘R)**.
7. The first launch is blocked until you trust the developer. On the iPhone, open **Settings → General → VPN & Device Management**, tap your Apple ID, then tap **Trust**. Launch GazeTrace again and allow camera access.

A free Personal Team build expires after **7 days**. Press Run again to reinstall it. Your sessions stay on the phone.

### Taking the test

1. Hold the phone like a book at eye level, in good light. The distance guide turns green between 25 and 45 cm.
2. Follow the 13 dots without moving your head, then the 5 checking dots. Aim for an accuracy of 2.5° or better. If it's worse, tap **Recalibrate**.
3. Read the passage silently, tap **I'm done**, and answer the two questions.
4. Explore the report and share it as PDF, PNG or JSON.

## TestFlight (to share with testers)

TestFlight needs a paid **Apple Developer Program** membership ($99/year, a cost outside AWS).

1. In Xcode, set Team to your paid team and the bundle ID to one you own.
2. In [App Store Connect](https://appstoreconnect.apple.com), go to **Apps → + → New App**, choose iOS, enter the bundle ID, and use the name "GazeTrace" or a variant if that one is taken.
3. In Xcode, choose **Product → Archive**, then in the Organizer choose **Distribute App → App Store Connect → Upload**. `ITSAppUsesNonExemptEncryption` is already set to `false`, and the app icon is included.
4. In App Store Connect → **TestFlight**, add yourself as an internal tester. External testers need a short Beta App Review, so describe the camera use (on-device eye tracking, nothing uploaded).
5. Testers install the **TestFlight** app and accept the invite.

## Develop

```bash
cd ios/GazeTraceKit && swift test     # analysis library, runs on macOS and Linux
cd ios && xcodegen generate           # after adding or removing files
```

- `GazeTraceKit/`: the Swift package (no UIKit or ARKit), with types, layout, fixations, snapping, analysis, simulator, ridge regression and One Euro, screen geometry, blink and binocular metrics, the session JSON, and passages. It has 22 XCTests that mirror the web tests, plus ray/plane geometry, blink detection and JSON round trips.
- `GazeTrace/Tracking/`: `FaceGazeTracker` (ARKit), `GazeEngine` (features, model, smoothing, recording), and `DeviceProfile` (ppi and camera offset).
- `GazeTrace/Views/`: the test flow (distance → calibration → validation → reading → questions), the report, scanpath canvas, history, account and demo.
- `GazeTrace/Services/`: local session store, Amplify backend client (Better Auth `/auth`, PostgREST `/rest`), and the PDF/PNG/JSON exporter.
- CI: `.github/workflows/ios.yml` on `macos-latest` runs the XCTests on an iOS Simulator and builds the app for the Simulator and for iPhone hardware without code signing.

### Tuning notes for the first device run

- If the raw (uncalibrated) dot moves opposite to your eyes, that's expected. The front camera's axis conventions are learned by the calibration, so only the calibrated result matters.
- `GazeEngine` uses One Euro `minCutoff 1.0` and `beta 0.01` (points). Raise `minCutoff` for less lag, or lower it for less jitter.
- `CalibrationView` collects for 1.0 s after a 0.6 s settle per dot. People with slower saccades may need a longer settle.

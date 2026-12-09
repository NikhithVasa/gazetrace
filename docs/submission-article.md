# GazeTrace: the eye doctor's reading test, in any browser, on AWS Amplify

*Category: **Social Good** (#social-good) · Built for the AWS Amplify "Amplify Your Ideas" competition*

**Live app:** https://gazetrace.amplify.app · **Code:** https://github.com/NikhithVasa/gazetrace · **Demo video:** <VIDEO_URL>

## The idea

At a recent eye exam, my optometrist asked me to read a paragraph off a screen. When I finished, he turned the monitor around and showed me my own eyes, played back: a circle on every word I had stopped on, arrows hopping left to right, a dashed sweep back to the start of each new line, and one moment near the bottom where I had jumped back up to an earlier line and then read down again. It was word-level, and it was fascinating.

It also needs a clinical infrared eye tracker that costs thousands of dollars and lives in a specialist's office. Eye movements during reading (how often you stop, how long you stop, how often you go backwards, whether you lose your line) are among the things specialists look at for reading difficulties such as dyslexia and binocular vision problems. Most parents and teachers never get to see them.

**GazeTrace** brings that test to any laptop with a webcam. You calibrate by looking at 13 dots, read a short passage at your level (or paste your own text), and get a clinical-style report: an animated scanpath replay over the text, a word dwell heat map, a Visagraph-style eye-movement recording, and metrics such as reading speed, fixations per 100 words, average fixation duration, regression rate, return sweeps and skipped words. Signed-in users can save sessions and track them over time. It is an educational screening aid, not a diagnosis, and the app says so on every screen.

## How it is built

Everything privacy-sensitive happens in the browser. MediaPipe's Face Landmarker finds 478 face landmarks, including the irises, on each webcam frame. From those I compute where each iris sits inside its eye (normalized for head roll) together with head pose. A per-user ridge regression, fitted to the 13 calibration points, maps those features to screen coordinates, and a One Euro filter smooths the output. A five-point validation reports accuracy in pixels and degrees, and a drift check on the first word removes any remaining offset before you start reading. Video never leaves the device.

The analysis pipeline is plain TypeScript with unit tests. It median-smooths the samples, detects fixations with a dispersion-threshold (I-DT) algorithm whose threshold adapts to the measured noise, assigns fixations to lines, snaps them to words, and classifies every saccade: forward, refixation, regression within a line, look-back to an earlier line, return sweep, or line skip.

AWS Amplify Gen 3 runs the rest. I built it with the **AWS Agent Toolkit's aws-amplify skill**. My coding agent read the skill and ran `aws amplifygen3 local init --type fullstack` to scaffold `amplify.jsonc`, then `local migration create` for the `reading_sessions` table. Following the skill, that one migration also enables row level security and adds owner-only policies on `auth.uid()`. The Vite build inlines the backend URL and publishable key, and the browser uses `@aws-amplifygen3/backend-client-js` for sign-in and the Data API. One `aws amplifygen3 deploy` builds the static site, applies the migration to managed Postgres, and puts everything behind Amplify's CDN and managed firewall.

## My "aha" moment

My first version snapped each fixation to the nearest line. On clean simulated data it was perfect. With webcam-like noise and a little vertical drift it fell apart: the reader appeared to jump between lines constantly. Webcam trackers rarely just jitter. They drift and compress vertically, so a whole region of the page reads half a line too low.

The fix came from reading research on vertical drift correction. First, **stretch**: search for the vertical offset and scale that best fit all the fixations onto the line centres. Then **chain**: group consecutive fixations that move along a line into runs, and assign each run to a line as a whole. On my simulated readers with webcam-level noise and drift, line accuracy went from about 55% with nearest-line snapping to 100% (over 90% is now a unit-test requirement). It handles real look-backs too: my test reproduces my own "jumped back four lines near the bottom" moment exactly.

## A tip for builders

**Build a simulator before you build the UI.** I wrote a synthetic reader that produces realistic gaze: fixation durations, skipped short words, regressions, return-sweep undershoots, blinks, noise and drift, plus a scripted look-back. It drives the unit tests, it powers the no-webcam demo report for judges, and it let me tune the algorithms without spending hours staring into a camera. On the Amplify side, let the aws-amplify skill drive the backend. It insists on RLS and grants in the same migration that creates the table, which is exactly the habit you want.

## What I learned and what I would do differently

Webcam eye tracking is good enough for line-level and roughly word-level analysis if you design for its weaknesses: big type, generous line spacing, a strong calibration, drift correction, and honest accuracy reporting in degrees. It is not a clinical tracker, and the app is explicit about that. Next time I would collect a small labelled dataset with real readers (with consent) to tune thresholds and build age-appropriate reference ranges. I would also add binocular coordination metrics and an oral-reading mode with speech timing, and I would start the local Amplify stack in Docker on day one.

## What's next

- **Finish the iPhone companion on real hardware.** Safari can't use the iPhone's TrueDepth (Face ID) camera, so I started a native SwiftUI app in the same repo (`ios/`). It uses ARKit face tracking at 60 fps: each eye's gaze ray from the eye transforms and `lookAtPoint` is intersected with the screen plane, then a 13-point personal calibration and validation report accuracy in degrees. It adds blink rate and binocular metrics that a webcam can't give. The analysis is a Swift port that a test proves gives the same numbers as the TypeScript version, and sessions sync to the same Amplify Gen 3 backend, so they appear in web History. It builds and passes its tests in CI, but I haven't yet tuned it on a physical iPhone, which is the next step.
- Reference ranges built from consented real-reader data, with age-appropriate norms.
- Binocular coordination metrics and an oral-reading mode with speech timing.
- Sharing a report with an eye-care professional through a private link.

## What it costs to run

**$0 per month.** GazeTrace runs on the Amplify **Basic plan**. The frontend is a static Vite build on the CDN, and the backend is Amplify's managed Postgres, sign-in and Data API, all within the Basic allowances (100 GB transfer, 1M requests, and 100 BCU-hours plus 1 GB of storage per backend). I deliberately skipped Amazon Bedrock: the plain-language summary is rule-based and runs in the browser, so nothing in the app bills. A saved session is under 100 KB, so 1 GB holds more than 10,000 tests.

## Links

- Live app: https://gazetrace.amplify.app
- Code (MIT): https://github.com/NikhithVasa/gazetrace
- Demo video: <VIDEO_URL>

#AWSAmplifyCompetition #social-good

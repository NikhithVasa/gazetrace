# Demo video script (target 2:40, hard limit under 3:00)

**Upload title:** GazeTrace: the eye doctor's reading test in your browser (AWS Amplify Your Ideas)

**Description (must start with the hashtag):**

> #AWSAmplifyCompetition GazeTrace is a clinical-style reading eye-movement test that runs in the browser with just a webcam, built for the AWS Amplify "Amplify Your Ideas" competition (Social Good). Calibrate, read a passage, and replay every fixation, saccade, return sweep and look-back word by word. Built with the AWS Agent Toolkit aws-amplify skill and deployed on AWS Amplify Gen 3 (Basic plan, $0/month). Not a medical device.
> Live app: https://gazetrace.amplify.app · Code: https://github.com/NikhithVasa/gazetrace · Article: <ARTICLE_URL>

Recording notes: screen recording plus a small face-cam bubble, voice-over, no copyrighted music (silence or a royalty-free track you have rights to). Avoid showing third-party logos other than AWS.

| Time | On screen | Voice-over |
|---|---|---|
| 0:00–0:15 | Face-cam, then the GazeTrace home page with the animated scanpath | "Hi, I'm Nikhith. This is GazeTrace, my entry for the AWS Amplify **Amplify Your Ideas** competition. Last week at my eye exam the doctor tracked my eyes while I read a paragraph, and showed me every word I stopped on. I wanted anyone to be able to do that with just a webcam." |
| 0:15–0:30 | Home page: "Why it matters" card | "Eye movements during reading, like how often you stop and how often you go back, are among the things specialists look at for reading difficulties such as dyslexia. Clinical trackers cost thousands of dollars. GazeTrace is free, runs in the browser, and the video never leaves your device." |
| 0:30–0:50 | Take the test: camera check (face found, distance, fps), then calibration dots shrinking | "First, a camera check. MediaPipe finds my irises on-device. Then I look at and click thirteen dots, and GazeTrace fits a personal model of where I'm looking, with head-pose compensation." |
| 0:50–1:02 | Validation result card (accuracy in px and degrees) | "A five-point validation tells me how accurate it is, in pixels and degrees of visual angle. If it's poor, I recalibrate." |
| 1:02–1:25 | Choose a passage, then full-screen reading (briefly press G to show the gaze dot) | "I choose a passage at my level, or paste any text. A quick look at the dot corrects drift, and then I just read. Every word is measured on the page, so gaze can be mapped word by word." |
| 1:25–2:05 | Report: press Replay; point out numbered circles, red regression, the orange look-back, dashed return sweeps; toggle the heat map; scroll to the eye-movement recording | "Here's my report. Each circle is a fixation, numbered and sized by how long I looked. Arrows show direction. Red means I went back within a line. Here, near the bottom, the orange arrow shows I jumped back up four lines and read down again, just like at the doctor's office. This chart is the classic clinical recording: each line climbs like a staircase, and the line track shows the look-back as a jump." |
| 2:05–2:20 | Metric cards and plain-language summary, then Export PDF | "Reading speed, fixations per 100 words, fixation duration and regression rate, each compared with typical adult ranges and explained in plain language. I can export it as a PDF." |
| 2:20–2:40 | Terminal: `aws amplifygen3 deploy` output; `amplify.jsonc`; the migration with RLS; History page signed in | "Under the hood: I built it with the AWS Agent Toolkit's Amplify skill. One `aws amplifygen3 deploy` ships the site plus a managed Postgres backend with sign-in, and row level security keeps every session private to its owner. It all runs on the free Basic plan, so it costs zero dollars a month." |
| 2:40–2:50 | Home page, disclaimer visible | "GazeTrace isn't a medical device, but it's a free first look for parents, teachers and readers everywhere. Thanks for watching, and thanks to AWS Amplify!" |

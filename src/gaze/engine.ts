import type { FaceLandmarker } from '@mediapipe/tasks-vision'
import { extractFeatures, estimateDistanceCm, type FaceFeatures } from './features'
import { fitModel, predict, type CalibPoint, type GazeModel } from './model'
import { OneEuro } from './oneEuro'

export type GazeMode = 'webcam' | 'mouse'

export interface LiveSample {
  /** performance.now() */
  t: number
  /** viewport CSS px */
  x: number
  y: number
  valid: boolean
}

export interface EngineStatus {
  ready: boolean
  face: boolean
  fps: number
  distanceCm: number
  /** normalised nose position in the camera frame (for framing guidance) */
  cx: number
  cy: number
  blink: boolean
  calibrated: boolean
}

const WASM = 'https://cdn.jsdelivr.net/npm/@mediapipe/tasks-vision@1.3.0/wasm'
const MODEL = 'https://storage.googleapis.com/mediapipe-models/face_landmarker/face_landmarker/float16/1/face_landmarker.task'

type Listener = (s: LiveSample) => void

/**
 * Browser gaze engine. Webcam mode: MediaPipe Face Landmarker (478 landmarks incl. iris) ->
 * eye-in-head + head-pose features -> per-user ridge regression -> One Euro filter.
 * Mouse mode: the pointer stands in for gaze (for demos and machines without a camera).
 */
export class GazeEngine {
  mode: GazeMode = 'webcam'
  video: HTMLVideoElement | null = null
  private stream: MediaStream | null = null
  private landmarker: FaceLandmarker | null = null
  private model: GazeModel | null = null
  private fx = new OneEuro()
  private fy = new OneEuro()
  private listeners = new Set<Listener>()
  private raf = 0
  private lastVideoTime = -1
  private frames: number[] = []
  private mouse = { x: innerWidth / 2, y: innerHeight / 2 }
  private onMouse = (e: PointerEvent) => { this.mouse = { x: e.clientX, y: e.clientY } }
  /** additive correction from the drift check before reading */
  offset = { x: 0, y: 0 }
  last: FaceFeatures | null = null
  status: EngineStatus = { ready: false, face: false, fps: 0, distanceCm: 0, cx: 0.5, cy: 0.5, blink: false, calibrated: false }
  private statusListeners = new Set<(s: EngineStatus) => void>()

  async start(mode: GazeMode) {
    this.stop()
    this.mode = mode
    if (mode === 'mouse') {
      addEventListener('pointermove', this.onMouse)
      this.status = { ...this.status, ready: true, face: true, distanceCm: 60, calibrated: true }
      this.loop()
      return
    }
    const video = document.createElement('video')
    video.playsInline = true
    video.muted = true
    this.stream = await navigator.mediaDevices.getUserMedia({ video: { width: { ideal: 1280 }, height: { ideal: 720 }, facingMode: 'user', frameRate: { ideal: 30 } }, audio: false })
    video.srcObject = this.stream
    await video.play()
    this.video = video
    if (!this.landmarker) {
      const { FaceLandmarker, FilesetResolver } = await import('@mediapipe/tasks-vision')
      const fileset = await FilesetResolver.forVisionTasks(WASM)
      const opts = (delegate: 'GPU' | 'CPU') => ({
        baseOptions: { modelAssetPath: MODEL, delegate },
        runningMode: 'VIDEO' as const,
        numFaces: 1,
        outputFaceBlendshapes: false,
        outputFacialTransformationMatrixes: true,
      })
      try {
        this.landmarker = await FaceLandmarker.createFromOptions(fileset, opts('GPU'))
      } catch {
        this.landmarker = await FaceLandmarker.createFromOptions(fileset, opts('CPU'))
      }
    }
    this.status = { ...this.status, ready: true, calibrated: !!this.model }
    this.loop()
  }

  stop() {
    cancelAnimationFrame(this.raf)
    removeEventListener('pointermove', this.onMouse)
    this.stream?.getTracks().forEach((t) => t.stop())
    this.stream = null
    this.video = null
    this.status = { ...this.status, ready: false, face: false }
  }

  subscribe(fn: Listener) { this.listeners.add(fn); return () => { this.listeners.delete(fn) } }
  onStatus(fn: (s: EngineStatus) => void) { this.statusListeners.add(fn); fn(this.status); return () => { this.statusListeners.delete(fn) } }

  private emitStatus(patch: Partial<EngineStatus>) {
    this.status = { ...this.status, ...patch }
    this.statusListeners.forEach((f) => f(this.status))
  }

  private loop = () => {
    this.raf = requestAnimationFrame(this.loop)
    const now = performance.now()
    if (this.mode === 'mouse') {
      this.tick(now, true, this.mouse.x, this.mouse.y)
      return
    }
    const v = this.video
    if (!v || !this.landmarker || v.readyState < 2 || v.currentTime === this.lastVideoTime) return
    this.lastVideoTime = v.currentTime
    const res = this.landmarker.detectForVideo(v, now)
    const lm = res.faceLandmarks?.[0]
    if (!lm || lm.length < 474) {
      this.last = null
      this.emitStatus({ face: false })
      this.tick(now, false, NaN, NaN)
      return
    }
    const f = extractFeatures(lm, res.facialTransformationMatrixes?.[0]?.data ?? null, v.videoWidth)
    this.last = f
    const blink = f.open < 0.16
    this.emitStatus({ face: true, blink, distanceCm: estimateDistanceCm(f.irisPx, v.videoWidth), cx: f.cx, cy: f.cy })
    if (!this.model) { this.tick(now, false, NaN, NaN); return }
    const p = predict(this.model, f.v)
    this.tick(now, !blink, p.x, p.y)
  }

  private tick(now: number, valid: boolean, x: number, y: number) {
    this.frames.push(now)
    while (this.frames.length && now - this.frames[0] > 1000) this.frames.shift()
    if (this.frames.length % 10 === 0) this.emitStatus({ fps: this.frames.length })
    let sx = x, sy = y
    if (valid) {
      if (this.mode === 'webcam') { sx = this.fx.filter(x, now); sy = this.fy.filter(y, now) }
      sx += this.offset.x
      sy += this.offset.y
    }
    const s: LiveSample = { t: now, x: sx, y: sy, valid }
    this.listeners.forEach((fn) => fn(s))
  }

  /** Collect raw feature vectors for `ms` (webcam) — used per calibration target. */
  collectFeatures(ms: number): Promise<number[][]> {
    return new Promise((resolve) => {
      const out: number[][] = []
      const t0 = performance.now()
      const step = () => {
        if (this.mode === 'mouse') out.push([this.mouse.x, this.mouse.y])
        else if (this.last && this.last.open >= 0.16) out.push([...this.last.v])
        if (performance.now() - t0 < ms) requestAnimationFrame(step)
        else resolve(out)
      }
      step()
    })
  }

  /** Collect filtered gaze predictions for `ms` — used for validation and the drift check. */
  collectGaze(ms: number): Promise<LiveSample[]> {
    return new Promise((resolve) => {
      const out: LiveSample[] = []
      const off = this.subscribe((s) => s.valid && out.push(s))
      setTimeout(() => { off(); resolve(out) }, ms)
    })
  }

  calibrate(points: CalibPoint[]): boolean {
    this.offset = { x: 0, y: 0 }
    if (this.mode === 'mouse') { this.emitStatus({ calibrated: true }); return true }
    const m = fitModel(points)
    if (!m) return false
    this.model = m
    this.fx.reset(); this.fy.reset()
    this.emitStatus({ calibrated: true })
    return true
  }

  resetCalibration() {
    this.model = null
    this.offset = { x: 0, y: 0 }
    this.emitStatus({ calibrated: this.mode === 'mouse' })
  }
}

export const engine = new GazeEngine()

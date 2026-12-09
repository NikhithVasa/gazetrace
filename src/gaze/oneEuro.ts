/** One Euro filter (Casiez, Roussel & Vogel, CHI 2012): low lag on saccades, strong smoothing during fixations. */
class LowPass {
  private y: number | null = null
  filter(x: number, a: number) {
    this.y = this.y === null ? x : a * x + (1 - a) * this.y
    return this.y
  }
  last() { return this.y }
  reset() { this.y = null }
}

export class OneEuro {
  private x = new LowPass()
  private dx = new LowPass()
  private tPrev: number | null = null
  minCutoff: number
  beta: number
  dCutoff: number
  constructor(minCutoff = 1.2, beta = 0.012, dCutoff = 1.0) {
    this.minCutoff = minCutoff
    this.beta = beta
    this.dCutoff = dCutoff
  }
  private alpha(cutoff: number, dt: number) {
    const tau = 1 / (2 * Math.PI * cutoff)
    return 1 / (1 + tau / dt)
  }
  filter(v: number, tMs: number) {
    const dt = this.tPrev === null ? 1 / 30 : Math.max(1e-3, (tMs - this.tPrev) / 1000)
    this.tPrev = tMs
    const prev = this.x.last()
    const dv = prev === null ? 0 : (v - prev) / dt
    const edv = this.dx.filter(dv, this.alpha(this.dCutoff, dt))
    const cutoff = this.minCutoff + this.beta * Math.abs(edv)
    return this.x.filter(v, this.alpha(cutoff, dt))
  }
  reset() { this.x.reset(); this.dx.reset(); this.tPrev = null }
}

/** Solve (XᵀX + λI)w = Xᵀy by Gaussian elimination with partial pivoting. Bias (column 0) is not penalised. */
export function ridgeFit(X: number[][], y: number[], lambda: number): number[] {
  const d = X[0].length
  const A = Array.from({ length: d }, () => new Array(d + 1).fill(0))
  for (let r = 0; r < X.length; r++) {
    const row = X[r]
    for (let i = 0; i < d; i++) {
      A[i][d] += row[i] * y[r]
      for (let j = 0; j < d; j++) A[i][j] += row[i] * row[j]
    }
  }
  for (let i = 1; i < d; i++) A[i][i] += lambda
  for (let c = 0; c < d; c++) {
    let p = c
    for (let r = c + 1; r < d; r++) if (Math.abs(A[r][c]) > Math.abs(A[p][c])) p = r
    ;[A[c], A[p]] = [A[p], A[c]]
    const piv = A[c][c] || 1e-12
    for (let r = 0; r < d; r++) {
      if (r === c) continue
      const f = A[r][c] / piv
      if (f === 0) continue
      for (let k = c; k <= d; k++) A[r][k] -= f * A[c][k]
    }
  }
  return A.map((row, i) => row[d] / (row[i] || 1e-12))
}

export const dot = (a: number[], b: number[]) => a.reduce((s, v, i) => s + v * b[i], 0)

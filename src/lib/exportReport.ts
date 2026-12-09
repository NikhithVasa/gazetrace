import { toPng } from 'html-to-image'

export async function reportPng(node: HTMLElement): Promise<string> {
  return toPng(node, { pixelRatio: 2, backgroundColor: '#0b1220', cacheBust: true })
}

export function download(dataUrl: string, name: string) {
  const a = document.createElement('a')
  a.href = dataUrl
  a.download = name
  a.click()
}

export async function exportPdf(node: HTMLElement, name: string) {
  const { jsPDF } = await import('jspdf')
  const png = await reportPng(node)
  const img = new Image()
  img.src = png
  await img.decode()
  const pdf = new jsPDF({ orientation: 'portrait', unit: 'pt', format: 'a4' })
  const pw = pdf.internal.pageSize.getWidth(), ph = pdf.internal.pageSize.getHeight()
  const margin = 24
  const w = pw - margin * 2
  const scale = w / img.width
  const pageImgH = (ph - margin * 2) / scale
  // slice the tall report image into A4 pages
  for (let y = 0, page = 0; y < img.height; y += pageImgH, page++) {
    const c = document.createElement('canvas')
    c.width = img.width
    c.height = Math.min(pageImgH, img.height - y)
    const ctx = c.getContext('2d')!
    ctx.fillStyle = '#0b1220'
    ctx.fillRect(0, 0, c.width, c.height)
    ctx.drawImage(img, 0, -y)
    if (page > 0) pdf.addPage()
    pdf.addImage(c.toDataURL('image/png'), 'PNG', margin, margin, w, c.height * scale)
  }
  pdf.save(name)
}

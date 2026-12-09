import SwiftUI
import GazeTraceKit

/// A static, print-styled report rendered with ImageRenderer to PDF and PNG.
struct PrintableReport: View {
    let session: Session
    let analysis: Analysis
    let binocular: BinocularMetrics?

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("GazeTrace reading report").font(.system(size: 22, weight: .bold))
            Text("\(session.passage.title) · \(session.passage.level) · \(SourceLabel.text(session.source)) · \(ResultsView.date(session.createdAt))")
                .font(.system(size: 10)).foregroundColor(.gray)
            Text("Scanpath").font(.system(size: 13, weight: .semibold))
            ScanpathCanvas(layout: session.layout, analysis: analysis, mode: .scanpath, ink: .black)
                .padding(6).overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.gray.opacity(0.4)))
            Text("Dwell heat map").font(.system(size: 13, weight: .semibold))
            ScanpathCanvas(layout: session.layout, analysis: analysis, mode: .heatmap, ink: .black)
                .padding(6).overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.gray.opacity(0.4)))
            Text("Metrics").font(.system(size: 13, weight: .semibold))
            ForEach(ResultsView.rows(analysis, binocular, session)) { r in
                HStack {
                    Text(r.name).font(.system(size: 10))
                    Spacer()
                    Text(r.value).font(.system(size: 10, weight: .bold))
                    Text(r.reference).font(.system(size: 9)).foregroundColor(.gray).frame(width: 150, alignment: .trailing)
                }
            }
            Text("Summary").font(.system(size: 13, weight: .semibold))
            ForEach(Array(PlainSummary.make(analysis, binocular: binocular).enumerated()), id: \.offset) { _, l in
                Text("• " + l).font(.system(size: 10))
            }
            Text("Educational screening aid, not a medical device or diagnosis. Generated on-device by GazeTrace for iPhone.")
                .font(.system(size: 8)).foregroundColor(.gray)
        }
        .padding(32)
        .frame(width: 612)
        .background(Color.white)
        .foregroundColor(.black)
        .environment(\.colorScheme, .light)
    }
}

@MainActor
enum Exporter {
    static func files(session: Session, analysis: Analysis, binocular: BinocularMetrics?) -> [URL] {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("export-\(session.id)", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let base = "gazetrace-\(session.passage.id)-\(session.id)"
        var out: [URL] = []

        let renderer = ImageRenderer(content: PrintableReport(session: session, analysis: analysis, binocular: binocular))
        renderer.proposedSize = .init(width: 612, height: nil)

        let pdf = dir.appendingPathComponent("\(base).pdf")
        renderer.render { size, draw in
            var box = CGRect(origin: .zero, size: size)
            guard let ctx = CGContext(pdf as CFURL, mediaBox: &box, nil) else { return }
            ctx.beginPDFPage(nil)
            draw(ctx)
            ctx.endPDFPage()
            ctx.closePDF()
        }
        if FileManager.default.fileExists(atPath: pdf.path) { out.append(pdf) }

        renderer.scale = 2
        if let png = renderer.uiImage?.pngData() {
            let u = dir.appendingPathComponent("\(base).png")
            if (try? png.write(to: u)) != nil { out.append(u) }
        }

        if let json = try? session.compacted().jsonData(pretty: true) {
            let u = dir.appendingPathComponent("\(base).json")
            if (try? json.write(to: u)) != nil { out.append(u) }
        }
        return out
    }
}

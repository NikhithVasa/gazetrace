import Foundation

public enum TextLayout {
    /// Group word boxes into lines by vertical centre and renumber them top-to-bottom.
    public static func buildLines(_ words: inout [WordBox]) -> [LineBox] {
        var lines: [LineBox] = []
        for idx in words.indices {
            let w = words[idx]
            let cy = w.y + w.h / 2
            if let li = lines.firstIndex(where: { abs($0.cy - cy) < w.h * 0.5 }) {
                lines[li].top = min(lines[li].top, w.y)
                lines[li].bottom = max(lines[li].bottom, w.y + w.h)
                lines[li].left = min(lines[li].left, w.x)
                lines[li].right = max(lines[li].right, w.x + w.w)
                lines[li].firstWord = min(lines[li].firstWord, w.i)
                lines[li].lastWord = max(lines[li].lastWord, w.i)
            } else {
                lines.append(LineBox(i: lines.count, cy: cy, top: w.y, bottom: w.y + w.h, left: w.x, right: w.x + w.w, firstWord: w.i, lastWord: w.i))
            }
        }
        lines.sort { $0.cy < $1.cy }
        for li in lines.indices {
            lines[li].i = li
            for k in lines[li].firstWord...lines[li].lastWord { words[k].line = li }
        }
        return lines
    }

    /// Greedy word wrap with a caller-supplied measuring function (UIKit on device, a
    /// character-width model in tests). Returns boxes in container coordinates.
    public static func layout(text: String, width: Double, fontSize: Double, lineHeightFactor: Double = 2.4,
                              inset: Double = 0, measure: (String) -> Double) -> Layout {
        let tokens = text.split(whereSeparator: { $0.isWhitespace }).map(String.init)
        let lineHeight = fontSize * lineHeightFactor
        let boxH = fontSize * 1.3
        let space = measure(" ") * 1.6
        var words: [WordBox] = []
        var x = inset
        var row = 0
        for (i, t) in tokens.enumerated() {
            let w = measure(t)
            if x + w > width - inset && x > inset {
                row += 1
                x = inset
            }
            words.append(WordBox(i: i, text: t, line: row, x: x, y: inset + Double(row) * lineHeight + (lineHeight - boxH) / 2, w: w, h: boxH))
            x += w + space
        }
        let lines = buildLines(&words)
        return Layout(width: width, height: inset * 2 + Double(row + 1) * lineHeight, words: words, lines: lines, fontSize: fontSize)
    }

    /// Monospace-ish layout used by tests and the demo when no font metrics are available.
    public static func synthetic(_ text: String, width: Double = 1000, fontSize: Double = 26, left: Double = 40) -> Layout {
        layout(text: text, width: width, fontSize: fontSize, inset: left) { s in s == " " ? fontSize * 0.55 / 1.6 * 1.0 : Double(s.count) * fontSize * 0.55 }
    }

    public static func lineSpacing(_ lines: [LineBox]) -> Double {
        guard lines.count >= 2 else { return (lines.first?.bottom ?? 40) - (lines.first?.top ?? 0) }
        return (lines[lines.count - 1].cy - lines[0].cy) / Double(lines.count - 1)
    }
}

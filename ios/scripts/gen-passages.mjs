// Generates ios/GazeTraceKit/Sources/GazeTraceKit/Passages.swift from the web app's passages
// so both apps use identical texts and questions. Run: node ios/scripts/gen-passages.mjs
import { writeFileSync } from 'node:fs'
import { PASSAGES } from '../../src/data/passages.ts'
const q = (s) => JSON.stringify(s)
const body = PASSAGES.map((p) => `        Passage(id: ${q(p.id)}, title: ${q(p.title)}, level: ${q(p.level)},
                text: ${q(p.text)},
                questions: [
${p.questions.map((x) => `                    Question(q: ${q(x.q)}, options: [${x.options.map(q).join(', ')}], answer: ${x.answer}),`).join('\n')}
                ]),`).join('\n')
writeFileSync(new URL('../GazeTraceKit/Sources/GazeTraceKit/Passages.swift', import.meta.url), `// GENERATED from src/data/passages.ts by ios/scripts/gen-passages.mjs — do not edit by hand.
import Foundation

public struct Question: Codable, Hashable, Sendable {
    public var q: String
    public var options: [String]
    public var answer: Int
}

public struct Passage: Codable, Hashable, Identifiable, Sendable {
    public var id: String
    public var title: String
    public var level: String
    public var text: String
    public var questions: [Question]
}

public enum Passages {
    public static let all: [Passage] = [
${body}
    ]
}
`)
console.log('wrote Passages.swift')

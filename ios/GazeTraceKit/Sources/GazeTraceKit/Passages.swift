// GENERATED from src/data/passages.ts by ios/scripts/gen-passages.mjs — do not edit by hand.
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
        Passage(id: "g2-garden", title: "The Garden Box", level: "Grade 2",
                text: "Mia had a small box of dirt by her window. She put three seeds in the box and gave them a cup of water. Every day she looked at the box, but nothing grew. On the fifth day she saw a tiny green leaf. The next week there were two more. Mia was so happy that she drew a picture of her plants and showed it to her dad.",
                questions: [
                    Question(q: "How many seeds did Mia plant?", options: ["Two", "Three", "Five"], answer: 1),
                    Question(q: "When did she see the first leaf?", options: ["The first day", "The fifth day", "After a month"], answer: 1),
                ]),
        Passage(id: "g5-lighthouse", title: "The Last Lighthouse Keeper", level: "Grade 5",
                text: "For forty years, Thomas climbed the spiral stairs of the lighthouse every evening to light the great lamp. Ships far out at sea watched for its beam to know where the rocks were hidden. When the town finally installed an automatic light, Thomas was told he could rest. Instead, he kept climbing the stairs each night, just to watch the beam sweep across the water and make sure it never failed.",
                questions: [
                    Question(q: "Why did ships watch for the light?", options: ["To find the harbor café", "To know where the rocks were", "To tell the time"], answer: 1),
                    Question(q: "What did Thomas do after the light became automatic?", options: ["Moved away", "Kept climbing the stairs", "Turned it off"], answer: 1),
                ]),
        Passage(id: "g8-salmon", title: "The Journey Upstream", level: "Grade 8",
                text: "Each autumn, salmon in the Pacific Northwest return from the ocean to the very streams where they hatched. Scientists believe the fish navigate using the earth’s magnetic field to reach the right coastline, and then follow the distinct chemical scent of their home river. The journey is exhausting: they stop eating, leap over waterfalls, and avoid bears and eagles. Their bodies, once they spawn and die, return nutrients to the forest that surrounds the stream.",
                questions: [
                    Question(q: "What helps salmon find their home river near the coast?", options: ["Its scent", "The moon", "Water temperature only"], answer: 0),
                    Question(q: "What happens to the nutrients from their bodies?", options: ["They wash out to sea", "They feed the surrounding forest", "They are lost"], answer: 1),
                ]),
        Passage(id: "adult-reading", title: "How We Really Read", level: "Adult",
                text: "Reading feels smooth, but our eyes actually move in quick jumps called saccades, pausing for about a quarter of a second on most words. During each pause, called a fixation, we take in only a few letters sharply; the rest of the line is a blur. Skilled readers skip many short words entirely and occasionally jump backwards to check something they misread. Measuring these movements gives clinicians a window into how the visual system and language processing work together.",
                questions: [
                    Question(q: "What is a fixation?", options: ["A jump between words", "A brief pause on a word", "A type of blur"], answer: 1),
                    Question(q: "Which words do skilled readers often skip?", options: ["Long words", "Short words", "The last word of each line"], answer: 1),
                ]),
    ]
}

import Foundation
import Vision

// Read one supplied test image. No screen access or file discovery.
struct Token: Codable {
    let word: String
    let x: Double
    let y: Double
    let row: Int
}

@main
enum Words {
    static func main() throws {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .fast
        request.usesLanguageCorrection = false
        let data = FileHandle.standardInput.readDataToEndOfFile()
        try VNImageRequestHandler(data: data).perform([request])
        var words: [Token] = []
        for (line, observation) in (request.results ?? []).enumerated() {
            guard let text = observation.topCandidates(1).first else { continue }
            for part in text.string.split(whereSeparator: { $0.isWhitespace }) {
                guard let box = try text.boundingBox(for: part.startIndex..<part.endIndex)?.boundingBox else { continue }
                words.append(Token(word: String(part), x: box.midX, y: 1 - box.midY, row: line))
            }
        }
        FileHandle.standardOutput.write(try JSONEncoder().encode(words))
    }
}

import AppKit
import Vision
import os

/// One immutable image. Coordinates use the same bottom-left origin as Vision.
final class WindowSnapshot: Sendable {
    fileprivate let index = OSAllocatedUnfairLock<[WindowLine]?>(initialState: nil)
    let image: CGImage
    init(_ image: CGImage) { self.image = image }
}

struct WindowLine: Equatable, Sendable {
    let text: String
    let box: CGRect

    func rect(in canvas: CGRect) -> CGRect {
        CGRect(x: canvas.minX + box.minX * canvas.width, y: canvas.minY + box.minY * canvas.height,
               width: box.width * canvas.width, height: box.height * canvas.height)
    }

    func mark(in context: CGContext, canvas: CGRect, current: Bool) {
        let rect = rect(in: canvas).insetBy(dx: -4, dy: -3)
        context.saveGState()
        let path = CGPath(roundedRect: rect, cornerWidth: 5, cornerHeight: 5, transform: nil)
        context.setFillColor(red: 1, green: 0.72, blue: 0.18, alpha: current ? 0.24 : 0.10)
        context.setStrokeColor(red: 1, green: 0.74, blue: 0.22, alpha: current ? 1 : 0.6)
        context.setLineWidth(current ? 3 : 1)
        context.addPath(path)
        context.drawPath(using: .fillStroke)
        context.restoreGState()
    }
}

enum WindowSearch {
    static func read(_ snapshot: WindowSnapshot) throws -> [WindowLine] {
        #if REFERENCE_SEARCH
        return try recognize(snapshot)
        #else
        return try snapshot.index.withLock { lines in
            if let lines { return lines }
            let result = try recognize(snapshot)
            lines = result
            return result
        }
        #endif
    }

    private static func recognize(_ snapshot: WindowSnapshot) throws -> [WindowLine] {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = false
        try VNImageRequestHandler(cgImage: snapshot.image).perform([request])
        return (request.results ?? []).compactMap { result in
            guard let text = result.topCandidates(1).first?.string else { return nil }
            return WindowLine(text: text, box: result.boundingBox)
        }
    }

    static func matches(_ query: String, in lines: [WindowLine]) -> [WindowLine] {
        let raw = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let lower = raw.lowercased()
        let prefix = ["show me where ", "where is ", "show me ", "find ", "locate "].first { lower.hasPrefix($0) }
        let phrase = String(raw.dropFirst(prefix?.count ?? 0))
            .trimmingCharacters(in: .whitespacesAndNewlines.union(CharacterSet(charactersIn: "?")))
        guard !phrase.isEmpty else { return [] }
        let matching = lines.filter { $0.text.localizedCaseInsensitiveContains(phrase) }
        return matching.sorted {
            if $0.box.midY != $1.box.midY { return $0.box.midY > $1.box.midY }
            return $0.box.midX < $1.box.midX
        }
    }
}

import XCTest

/// Asserts that two frames share a horizontal center line, within `tolerance` points.
func assertSameCenterline(_ a: CGRect, _ b: CGRect, tolerance: CGFloat = 0.5,
                          file: StaticString = #filePath, line: UInt = #line) {
    XCTAssertEqual(a.midY, b.midY, accuracy: tolerance, "midY of \(a) and \(b)", file: file, line: line)
}

/// Asserts that `upper` ends above `lower`, with at least `gap` points between them.
func assertAbove(_ upper: CGRect, _ lower: CGRect, gap: CGFloat = 0,
                 file: StaticString = #filePath, line: UInt = #line) {
    XCTAssertLessThanOrEqual(upper.maxY + gap, lower.minY, "\(upper) above \(lower)", file: file, line: line)
}

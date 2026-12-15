import SwiftUI

/// The agent marks (polish audit 7.1). Each is original and drawn from paths here.
enum AgentMarkStyle: String, CaseIterable, Identifiable {
    case prompt
    case orb
    case pulse
    case orbit
    case pixel
    #if KESSIK_HOME
    case tern
    case sprig
    case bloom
    #endif

    var id: String { rawValue }

    /// The default mark for Everything and for the public edition's one agent.
    static let standard: AgentMarkStyle = .prompt

    var name: String {
        switch self {
        case .prompt: "Prompt"
        case .orb: "Orb"
        case .pulse: "Pulse"
        case .orbit: "Orbit"
        case .pixel: "Pixel"
        #if KESSIK_HOME
        case .tern: "Tern"
        case .sprig: "Sprig"
        case .bloom: "Bloom"
        #endif
        }
    }

    var drawing: any AgentMarkDrawing {
        switch self {
        case .prompt: PromptMark()
        case .orb: OrbMark()
        case .pulse: PulseMark()
        case .orbit: OrbitMark()
        case .pixel: PixelMark()
        #if KESSIK_HOME
        case .tern: TernMark()
        case .sprig: SprigMark()
        case .bloom: BloomMark()
        #endif
        }
    }

    /// A stable mark for a project channel made automatically, from the repo name. The same hash as
    /// `RepoLook` picks its color with; Swift's own `hashValue` changes between launches.
    static func forRepo(_ repo: String) -> AgentMarkStyle {
        let name = repo.lowercased()
        let sum = name.unicodeScalars.reduce(0) { ($0 &* 31 &+ Int($1.value)) & 0xFFFF }
        // An unsaved project must keep its original face when the picker gains new choices.
        let defaults: [Self] = [.prompt, .orb, .pulse, .orbit, .pixel]
        return defaults[sum % defaults.count]
    }
}

/// One mark's drawing. `draw` gets a context whose origin is the top left of a square of `size`,
/// and the pose of this moment. States only change the pose, so one method draws every state.
protocol AgentMarkDrawing {
    func draw(in context: inout GraphicsContext, size: CGSize, pose: AgentPose)
}

// MARK: - Shared parts

private extension GraphicsContext {
    func line(_ path: Path, _ pose: AgentPose, width: CGFloat? = nil, opacity: Double = 1) {
        stroke(path, with: .color(pose.color.opacity(opacity)),
               style: StrokeStyle(lineWidth: width ?? pose.lineWidth, lineCap: .round, lineJoin: .round))
    }

    func dot(at point: CGPoint, radius: CGFloat, _ pose: AgentPose, opacity: Double = 1) {
        fill(Path(ellipseIn: CGRect(x: point.x - radius, y: point.y - radius, width: 2 * radius, height: 2 * radius)),
             with: .color(pose.color.opacity(opacity)))
    }
}

private enum Face {
    /// A mouth from `left` to `right`. A smile bows the middle down, so the ends sit higher.
    static func mouth(from left: CGPoint, to right: CGPoint, curve: CGFloat, depth: CGFloat) -> Path {
        var path = Path()
        path.move(to: left)
        let mid = CGPoint(x: (left.x + right.x) / 2, y: (left.y + right.y) / 2 + curve * depth)
        path.addQuadCurve(to: right, control: mid)
        return path
    }

    /// A short zigzag mouth: startled.
    static func zigzag(center: CGPoint, width: CGFloat, height: CGFloat) -> Path {
        var path = Path()
        let steps = 4
        for i in 0...steps {
            let x = center.x - width / 2 + width * CGFloat(i) / CGFloat(steps)
            let y = center.y + (i.isMultiple(of: 2) ? height / 2 : -height / 2)
            if i == 0 { path.move(to: CGPoint(x: x, y: y)) } else { path.addLine(to: CGPoint(x: x, y: y)) }
        }
        return path
    }

    /// A small cross: an eye in the error state.
    static func cross(at center: CGPoint, radius r: CGFloat) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: center.x - r, y: center.y - r))
        path.addLine(to: CGPoint(x: center.x + r, y: center.y + r))
        path.move(to: CGPoint(x: center.x + r, y: center.y - r))
        path.addLine(to: CGPoint(x: center.x - r, y: center.y + r))
        return path
    }

    /// Three level bars: a speaking mouth.
    static func bars(center: CGPoint, width: CGFloat, maxHeight: CGFloat, level: CGFloat, phase: CGFloat) -> Path {
        var path = Path()
        let shares: [CGFloat] = [0.6, 1, 0.75]
        for (i, share) in shares.enumerated() {
            let x = center.x + (CGFloat(i) - 1) * width / 2
            let h = max(maxHeight * 0.12, maxHeight * level * share)
            path.move(to: CGPoint(x: x, y: center.y - h / 2))
            path.addLine(to: CGPoint(x: x, y: center.y + h / 2))
        }
        return path
    }

    /// The eye openness of this moment, with the blink, the focus and a small floor so a closed
    /// eye still draws a line.
    static func openness(_ pose: AgentPose) -> CGFloat {
        max(0.12, pose.eyeOpen * (1 - pose.blink) * (1 - 0.35 * pose.focus))
    }
}

// MARK: - 1. Prompt

/// A chevron (the eye) and an underscore (the mouth). The underscore blinks as a cursor does.
struct PromptMark: AgentMarkDrawing {
    func draw(in context: inout GraphicsContext, size: CGSize, pose: AgentPose) {
        let s = size.width
        // The eye. Working: it steps right and returns, as if typing. Not connected: it tilts down.
        let step = pose.focus * 0.07 * s * (pose.phase < 0.5 ? sin(.pi * pose.phase * 2) : 0)
        let eyeCenter = CGPoint(x: 0.32 * s + step + pose.lookX * 0.06 * s, y: 0.42 * s + pose.lookY * 0.05 * s)
        var eye = context
        eye.translateBy(x: eyeCenter.x, y: eyeCenter.y)
        eye.rotate(by: .degrees(20 * pose.sag))
        if pose.mood == .error {
            eye.line(Face.cross(at: .zero, radius: 0.09 * s), pose)
        } else {
            let half = 0.15 * s * min(1.3, max(0.25, Face.openness(pose) + 0.15))
            var chevron = Path()
            chevron.move(to: CGPoint(x: -0.09 * s, y: -half))
            chevron.addLine(to: CGPoint(x: 0.09 * s, y: 0))
            chevron.addLine(to: CGPoint(x: -0.09 * s, y: half))
            eye.line(chevron, pose)
        }

        // The mouth: an underscore that bows with the mood.
        let left = CGPoint(x: 0.52 * s, y: 0.68 * s)
        let right = CGPoint(x: 0.86 * s, y: 0.68 * s)
        let center = CGPoint(x: (left.x + right.x) / 2, y: left.y)
        switch pose.mood {
        case .error:
            context.line(Face.zigzag(center: center, width: 0.3 * s, height: 0.09 * s), pose)
        case .speaking:
            context.line(Face.bars(center: CGPoint(x: center.x, y: center.y - 0.06 * s), width: 0.24 * s,
                                   maxHeight: 0.3 * s, level: pose.level, phase: pose.phase), pose)
        default:
            // The cursor blink dims the underscore; a short mouth when focused.
            let shorten = pose.focus * 0.06 * s
            let path = Face.mouth(from: CGPoint(x: left.x + shorten, y: left.y),
                                  to: CGPoint(x: right.x - shorten, y: right.y),
                                  curve: pose.mouth, depth: 0.14 * s)
            context.line(path, pose, opacity: 1 - 0.75 * pose.blink)
        }
    }
}

// MARK: - 2. Orb

/// A soft round body with two dot eyes and a mouth arc. Working: a rounded square that turns a
/// quarter turn per beat. Not connected: the body sags into a wider, shorter oval.
struct OrbMark: AgentMarkDrawing {
    func draw(in context: inout GraphicsContext, size: CGSize, pose: AgentPose) {
        let s = size.width
        let c = CGPoint(x: s / 2, y: s / 2)
        let width = s * 0.84 * (1 + 0.14 * pose.sag) * (1 + 0.04 * pose.hop)
        let height = s * 0.84 * (1 - 0.16 * pose.sag) * (1 - 0.06 * pose.hop)
        let bodyRect = CGRect(x: c.x - width / 2, y: c.y + s * 0.42 - height, width: width, height: height)
        // Turn a quarter turn per beat, easing in and out.
        let beat = pose.phase
        let eased = beat * beat * (3 - 2 * beat)
        var body = context
        body.translateBy(x: bodyRect.midX, y: bodyRect.midY)
        body.rotate(by: .degrees(90 * Double(eased * pose.focus)))
        let corner = min(width, height) / 2 * (1 - 0.5 * pose.focus)
        let shape = Path(roundedRect: CGRect(x: -width / 2, y: -height / 2, width: width, height: height),
                         cornerRadius: corner, style: .continuous)
        body.fill(shape, with: .color(pose.color.opacity(0.16)))
        body.line(shape, pose)

        let faceY = bodyRect.midY + pose.lookY * 0.05 * s
        let eyeDX = 0.15 * s
        let eyeX = c.x + pose.lookX * 0.07 * s
        let eyeY = faceY - 0.06 * s
        for side in [-1.0, 1.0] {
            let point = CGPoint(x: eyeX + side * eyeDX, y: eyeY)
            if pose.mood == .error {
                context.line(Face.cross(at: point, radius: 0.05 * s), pose, width: pose.lineWidth * 0.8)
            } else {
                let r = 0.055 * s
                let open = min(1.3, Face.openness(pose))
                context.fill(Path(ellipseIn: CGRect(x: point.x - r, y: point.y - r * open, width: 2 * r, height: 2 * r * open)),
                             with: .color(pose.color))
            }
        }

        let mouthCenter = CGPoint(x: eyeX, y: faceY + 0.12 * s)
        switch pose.mood {
        case .error:
            context.line(Face.zigzag(center: mouthCenter, width: 0.2 * s, height: 0.06 * s), pose,
                         width: pose.lineWidth * 0.8)
        case .speaking, .listening where pose.level > 0:
            let h = max(0.03, 0.16 * pose.level) * s
            context.fill(Path(ellipseIn: CGRect(x: mouthCenter.x - 0.08 * s, y: mouthCenter.y - h / 2,
                                                width: 0.16 * s, height: h)),
                         with: .color(pose.color))
        default:
            let half = 0.1 * s * (1 - 0.35 * pose.focus)
            context.line(Face.mouth(from: CGPoint(x: mouthCenter.x - half, y: mouthCenter.y),
                                    to: CGPoint(x: mouthCenter.x + half, y: mouthCenter.y),
                                    curve: pose.mouth, depth: 0.1 * s), pose, width: pose.lineWidth * 0.8)
        }
    }
}

// MARK: - 3. Pulse

/// One line across a circle. Its shape is the mood: a smile, a travelling wave, a raised bump,
/// drooping ends, one spike, or the live voice level.
struct PulseMark: AgentMarkDrawing {
    func draw(in context: inout GraphicsContext, size: CGSize, pose: AgentPose) {
        let s = size.width
        let c = CGPoint(x: s / 2, y: s / 2)
        let r = s * 0.46
        context.line(Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r)), pose,
                     width: pose.lineWidth * 0.75, opacity: 0.55)

        let span = r * 0.72
        let samples = 32
        var path = Path()
        for i in 0...samples {
            let u = CGFloat(i) / CGFloat(samples) * 2 - 1   // -1 to 1 across the line
            path.addPoint(CGPoint(x: c.x + u * span, y: c.y + offset(u, pose) * s), first: i == 0)
        }
        context.line(path, pose)
    }

    /// The line's height at `u` (-1 to 1), as a share of the size. Down is positive.
    private func offset(_ u: CGFloat, _ pose: AgentPose) -> CGFloat {
        let shiftedU = u - pose.lookX * 0.35
        // A smile: the middle lower than the ends. A frown flips it.
        var y = pose.mouth * 0.09 * (1 - shiftedU * shiftedU) - pose.mouth * 0.03
        // Not connected: flat in the middle, the ends droop.
        let edge = max(0, abs(u) - 0.45) / 0.55
        y += pose.sag * (0.13 * edge * edge)
        // Working: a sine wave that travels left to right, fading at the ends.
        y += pose.focus * 0.08 * sin(2 * .pi * (u * 1.25 - pose.phase)) * (1 - u * u * 0.6)
        // Waiting: one raised bump that taps twice.
        y -= pose.alert * (0.06 + 0.1 * pose.hop) * exp(-u * u * 18)
        switch pose.mood {
        case .error:
            // One sharp spike.
            y -= 0.26 * max(0, 1 - abs(u) / 0.16)
        case .speaking, .listening:
            y -= pose.level * 0.2 * abs(sin(.pi * u * 3 + pose.level * 4)) * (1 - u * u)
        default:
            break
        }
        return y
    }
}

private extension Path {
    mutating func addPoint(_ point: CGPoint, first: Bool) {
        if first { move(to: point) } else { addLine(to: point) }
    }
}

// MARK: - 4. Orbit

/// A ring with a gap and one satellite dot. The gap faces up in a smile (a "U") and down in a
/// frown (an arch). Working: the dot orbits once per beat. Waiting: the dot hops outside the ring.
struct OrbitMark: AgentMarkDrawing {
    func draw(in context: inout GraphicsContext, size: CGSize, pose: AgentPose) {
        let s = size.width
        let c = CGPoint(x: s / 2, y: s / 2)
        let r = s * 0.36 * (1 + 0.06 * pose.level)
        // The gap's center angle: -90 degrees (up) for a smile, 90 (down) for a frown.
        let mood = max(-1, min(1, pose.mouth))
        let gapAngle = -90 + 180 * Double((1 - mood) / 2)
        let gapHalf = 34.0 * Double(1 - 0.3 * pose.focus)
        var ring = Path()
        ring.addArc(center: c, radius: r, startAngle: .degrees(gapAngle + gapHalf),
                    endAngle: .degrees(gapAngle + 360 - gapHalf), clockwise: false)
        context.line(ring, pose)

        // The satellite: rests in the gap, orbits while working, swings while connecting.
        let swing = Double(pose.lookX) * 40
        let orbit = Double(pose.focus * pose.phase) * 360
        let angle = Angle.degrees(gapAngle + orbit + swing)
        let distance = r * (1 + pose.alert * (0.12 + 0.3 * pose.hop))
        let point = CGPoint(x: c.x + distance * CGFloat(cos(angle.radians)),
                            y: c.y + distance * CGFloat(sin(angle.radians)))
        let dotR = max(pose.lineWidth * 0.9, s * 0.08) * (0.7 + 0.3 * min(1.3, pose.eyeOpen))
        if pose.mood == .error {
            context.line(Face.cross(at: point, radius: dotR), pose)
        } else {
            context.dot(at: point, radius: dotR, pose)
        }
        if pose.mood == .speaking {
            context.line(Face.bars(center: c, width: 0.26 * s, maxHeight: 0.32 * s, level: pose.level,
                                   phase: pose.phase), pose, width: pose.lineWidth * 0.8)
        }
    }
}

// MARK: - 5. Pixel

/// A 5 by 5 grid face in the terminal style: two pixel eyes and a mouth row.
struct PixelMark: AgentMarkDrawing {
    func draw(in context: inout GraphicsContext, size: CGSize, pose: AgentPose) {
        let s = size.width
        let cell = s / 5
        let pad = cell * 0.12
        func rect(_ col: CGFloat, _ row: CGFloat, height: CGFloat = 1) -> Path {
            Path(roundedRect: CGRect(x: col * cell + pad, y: row * cell + pad + (1 - height) * (cell - 2 * pad) / 2,
                                     width: cell - 2 * pad, height: max(cell * 0.12, height * (cell - 2 * pad))),
                 cornerRadius: cell * 0.18)
        }
        // The faint grid, so the face reads as pixels.
        for row in 0..<5 { for col in 0..<5 {
            context.fill(rect(CGFloat(col), CGFloat(row)), with: .color(pose.color.opacity(0.1)))
        } }

        // The eyes. Not connected drops the right eye one row. Error draws two "x" shapes.
        // Connecting: the eyes look left and right by whole cells.
        let look = pose.lookX.rounded()
        let eyeRow: CGFloat = 1
        let eyes: [(CGFloat, CGFloat)] = [(1 + look, eyeRow), (3 + look, eyeRow + (pose.sag > 0.5 ? 1 : 0))]
        for (col, row) in eyes {
            if pose.mood == .error {
                let center = CGPoint(x: (col + 0.5) * cell, y: (row + 0.5) * cell)
                context.line(Face.cross(at: center, radius: cell * 0.36), pose, width: max(1.5, cell * 0.28))
            } else {
                let open = min(1, Face.openness(pose) * (pose.alert > 0.5 ? 1.1 : 1))
                context.fill(rect(col, row, height: open), with: .color(pose.color))
            }
        }

        // The mouth row.
        let lit: [(CGFloat, CGFloat)]
        if pose.mood == .speaking || pose.mood == .listening {
            for col in 1...3 {
                let share = [0.6, 1.0, 0.75][col - 1]
                let h = max(0.25, pose.level * share)
                context.fill(rect(CGFloat(col), 3, height: h), with: .color(pose.color))
            }
            return
        } else if pose.mood == .error {
            lit = [(1, 3), (2, 4), (3, 3)]
        } else if pose.mouth > 0.4 {
            lit = [(0, 2), (1, 3), (2, 3), (3, 3), (4, 2)]
        } else if pose.mouth < -0.4 {
            lit = [(0, 4), (1, 3), (2, 3), (3, 3), (4, 4)]
        } else {
            lit = [(1, 3), (2, 3), (3, 3)]
        }
        // Working: a bright pixel scans across the mouth row; the rest dims.
        let scan = pose.focus > 0.5 ? Int(pose.phase * 5) : -1
        for (col, row) in lit {
            let dim = scan >= 0 && Int(col) != scan
            context.fill(rect(col, row), with: .color(pose.color.opacity(dim ? 0.45 : 1)))
        }
        if scan >= 0, !lit.contains(where: { Int($0.0) == scan }) {
            context.fill(rect(CGFloat(scan), 3), with: .color(pose.color))
        }
    }
}

#if KESSIK_HOME
// MARK: - 6. Tern

/// A paper bird. The long fold under the wing stays fixed as the two wing tips beat.
private struct TernMark: AgentMarkDrawing {
    func draw(in context: inout GraphicsContext, size: CGSize, pose: AgentPose) {
        context.scaleBy(x: size.width / 100, y: size.width / 100)
        context.translateBy(x: 4 * pose.lookX, y: 3 * pose.lookY)
        let beat = pose.focus * (1 - cos(2 * .pi * pose.phase)) / 2
        let drop = 36 * beat + 43 * pose.sag - 6 * pose.level

        func fold(_ points: CGPoint..., opacity: Double) {
            var path = Path()
            path.addLines(points)
            path.closeSubpath()
            context.fill(path, with: .color(pose.color.opacity(opacity)))
        }

        fold(CGPoint(x: 36, y: 53), CGPoint(x: 76, y: 9 + drop),
             CGPoint(x: 65, y: 50), opacity: 0.42)
        fold(CGPoint(x: 27, y: 60), CGPoint(x: 5, y: 11 + drop),
             CGPoint(x: 63, y: 42), opacity: 0.82)
        fold(CGPoint(x: 27, y: 60), CGPoint(x: 5, y: 11 + drop),
             CGPoint(x: 39, y: 54), opacity: 0.65)

        // Cut out the eye so the profile works on a sky, a chat bubble or plain paper.
        var body = Path()
        body.addLines([CGPoint(x: 2, y: 58), CGPoint(x: 27, y: 65),
                       CGPoint(x: 72, y: 39), CGPoint(x: 82, y: 40),
                       CGPoint(x: 100, y: 48), CGPoint(x: 84, y: 51),
                       CGPoint(x: 58, y: 70), CGPoint(x: 35, y: 73),
                       CGPoint(x: 6, y: 94), CGPoint(x: 21, y: 73)])
        body.closeSubpath()
        let eye = max(1.6, 4.7 * Face.openness(pose))
        body.addEllipse(in: CGRect(x: 68, y: 50 - eye, width: 10, height: eye * 2))
        context.fill(body, with: .color(pose.color), style: FillStyle(eoFill: true))
    }
}

// MARK: - 7. Sprig

/// A seed with a pair of new leaves. It turns toward a sound and nods while working.
private struct SprigMark: AgentMarkDrawing {
    func draw(in context: inout GraphicsContext, size: CGSize, pose: AgentPose) {
        context.scaleBy(x: size.width / 100, y: size.width / 100)
        let sway = 14 * pose.focus * sin(2 * .pi * pose.phase) + 12 * pose.lookX
        var crown = context
        crown.translateBy(x: 49, y: 35)
        crown.rotate(by: .degrees(sway + 29 * pose.sag))
        for direction: CGFloat in [-1, 1] {
            var leaf = crown
            leaf.scaleBy(x: direction, y: direction < 0 ? 0.67 : 1)
            let tip = CGPoint(x: 34, y: -30 - 4 * pose.level)
            var blade = Path()
            blade.move(to: .zero)
            blade.addQuadCurve(to: tip, control: CGPoint(x: -1, y: -32))
            blade.addQuadCurve(to: .zero, control: CGPoint(x: 34, y: 1))
            leaf.fill(blade, with: .color(pose.color.opacity(direction < 0 ? 0.65 : 1)))
        }
        let pod = Path(roundedRect: CGRect(x: 10, y: 36, width: 80, height: 58),
                       cornerRadius: 29, style: .continuous)
        context.fill(pod, with: .color(pose.color.opacity(0.14)))
        context.line(pod, pose, width: 7)
        context.translateBy(x: 50 + 8 * pose.lookX, y: 61 + 4 * pose.lookY)
        for side: CGFloat in [-1, 1] {
            if pose.mood == .error {
                context.line(Face.cross(at: CGPoint(x: side * 16, y: 0), radius: 5), pose, width: 5)
            } else {
                let h = max(2.5, 8 * Face.openness(pose))
                let eye = CGRect(x: side * 16 - 5, y: -h, width: 10, height: 2 * h)
                context.fill(Path(roundedRect: eye, cornerRadius: 5), with: .color(pose.color))
            }
        }
        if pose.mood == .speaking {
            context.dot(at: CGPoint(x: 0, y: 13), radius: 3 + 5 * pose.level, pose)
        } else {
            context.line(Face.mouth(from: CGPoint(x: -8, y: 13), to: CGPoint(x: 8, y: 13),
                                    curve: pose.mouth, depth: 8), pose, width: 5)
        }
    }
}

// MARK: - 8. Bloom

/// Eight overlapping petals. One turn of a petal advances the flower by exactly one spoke.
private struct BloomMark: AgentMarkDrawing {
    func draw(in context: inout GraphicsContext, size: CGSize, pose: AgentPose) {
        context.scaleBy(x: size.width / 100, y: size.width / 100)
        context.translateBy(x: 50, y: 50)
        let core = CGPoint(x: 6 * pose.lookX, y: 5 * pose.lookY)
        if pose.mood == .error {
            context.line(Face.cross(at: core, radius: 7), pose, width: 6)
        } else {
            let radius = 9 + pose.level * 4 + pose.alert * 2 - pose.blink * 4
            context.dot(at: core, radius: radius, pose)
        }

        context.rotate(by: .degrees(45 * pose.phase + 10 * pose.lookX))
        let tip = 48 - 12 * pose.sag - 5 * pose.blink + 3 * pose.hop
        let twist = 8 * pose.focus
        var petal = Path()
        petal.move(to: CGPoint(x: -5, y: -17))
        petal.addCurve(to: CGPoint(x: 12 + twist, y: -tip),
                       control1: CGPoint(x: -16, y: -31), control2: CGPoint(x: -8, y: -tip))
        petal.addCurve(to: CGPoint(x: 1, y: -17),
                       control1: CGPoint(x: 17 + twist, y: -36), control2: CGPoint(x: 12, y: -24))
        petal.closeSubpath()
        for _ in 0..<8 {
            context.fill(petal, with: .color(pose.color.opacity(0.78)))
            context.rotate(by: .degrees(45))
        }
    }
}
#endif

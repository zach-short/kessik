import SwiftUI
import UIKit

struct AgentMark: View {
    var style: AgentMarkStyle
    var level: CGFloat?
    var size: CGFloat
    var channelColor: Color
    var colorOverride: Color?
    var activity: String?
    var isActive: Bool
    var isPrimary: Bool

    private var fixedState: AgentMood
    private var signals: AgentSignals?

    init(style: AgentMarkStyle, state: AgentMood, level: CGFloat? = nil, size: CGFloat = 28,
         channelColor: Color = Theme.accent, colorOverride: Color? = nil, activity: String? = nil,
         isActive: Bool = true, isPrimary: Bool = false) {
        self.style = style
        self.fixedState = state
        self.level = level
        self.size = size
        self.channelColor = channelColor
        self.colorOverride = colorOverride
        self.activity = activity
        self.isActive = isActive
        self.isPrimary = isPrimary
    }

    init(style: AgentMarkStyle, signals: AgentSignals, level: CGFloat? = nil, size: CGFloat = 28,
         channelColor: Color = Theme.accent, colorOverride: Color? = nil, activity: String? = nil,
         isActive: Bool = true, isPrimary: Bool = false) {
        self.init(style: style, state: AgentMood.resolve(signals), level: level, size: size,
                  channelColor: channelColor, colorOverride: colorOverride, activity: activity,
                  isActive: isActive, isPrimary: isPrimary)
        self.signals = signals
    }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityDifferentiateWithoutColor) private var withoutColor
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.colorScheme) private var colorScheme
    @State private var onScreen = false
    @State private var changedAt = Date()
    @State private var shakeOver = false
    @State private var clock = Date()
    @State private var lostLink = false
    @State private var buzzCount = 0
    @State private var buzz: Buzz = .success

    var state: AgentMood {
        guard let signals else { return fixedState }
        return AgentMark.resolve(signals, clock: clock)
    }

    static func resolve(_ signals: AgentSignals, clock: Date) -> AgentMood {
        var at = signals
        at.now = max(signals.now, clock)
        return AgentMood.resolve(at)
    }

    static func errorHoldEnds(_ signals: AgentSignals?) -> Date? {
        guard let errorAt = signals?.errorAt else { return nil }
        return errorAt.addingTimeInterval(AgentMood.errorHold)
    }

    private var hasLoop: Bool {
        switch state {
        case .listening, .speaking: false
        case .error: !shakeOver
        default: true
        }
    }

    private var runs: Bool {
        isActive && onScreen && scenePhase == .active && !reduceMotion && hasLoop
    }

    private var color: Color {
        colorOverride ?? AgentMarkColor.color(for: state, channel: channelColor)
    }

    private var colorEnvironment: EnvironmentValues {
        var environment = EnvironmentValues()
        environment.colorScheme = colorScheme
        return environment
    }

    var body: some View {
        ZStack {
            if reduceMotion {
                still.id(state).transition(.opacity)
            } else {
                moving
            }
        }
        .frame(width: size, height: size)
        .animation(reduceMotion ? .easeInOut(duration: 0.2) : .spring(duration: 0.5, bounce: 0.25),
                   value: state)
        .onAppear {
            onScreen = true
            if state == .notConnected { lostLink = true }
        }
        .onDisappear { onScreen = false }
        .onChange(of: state) { old, new in
            changedAt = Date()
            shakeOver = new != .error
            let result = AgentMark.buzz(from: old, to: new, lostLink: lostLink)
            lostLink = result.lostLink
            guard isPrimary else { return }
            if new.announces {
                AccessibilityNotification.Announcement(new.label(activity: activity)).post()
            }
            if let kind = result.buzz {
                buzz = kind
                buzzCount += 1
            }
        }
        .task(id: changedAt) {
            guard state == .error else {
                shakeOver = true
                return
            }
            try? await Task.sleep(for: .milliseconds(400))
            if !Task.isCancelled { shakeOver = true }
        }
        .task(id: signals?.errorAt) {
            guard let end = AgentMark.errorHoldEnds(signals) else { return }
            let wait = end.timeIntervalSinceNow
            guard wait > 0 else { return }
            try? await Task.sleep(for: .seconds(wait + 0.05))
            if !Task.isCancelled { clock = Date() }
        }
        .sensoryFeedback(trigger: buzzCount) { _, _ in
            buzz == .warning ? .warning : .success
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(state.label(activity: activity))
        .accessibilityAddTraits(.isImage)
    }

    private var moving: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: !runs)) { timeline in
            AgentMarkFrame(
                style: style, mood: state,
                vector: AgentPoseVector(state, color: color, in: colorEnvironment),
                level: level ?? 0, size: size,
                time: runs ? timeline.date.timeIntervalSinceReferenceDate : 0,
                sinceChange: runs ? timeline.date.timeIntervalSince(changedAt) : 10,
                animated: runs, badge: withoutColor)
        }
    }

    private var still: some View {
        AgentMarkFrame(
            style: style, mood: state,
            vector: AgentPoseVector(state, color: color, in: colorEnvironment),
            level: level ?? 0, size: size, time: 0, sinceChange: 10,
            animated: false, badge: withoutColor, workingDots: true)
    }

    enum Buzz: Equatable {
        case warning
        case success
    }

    static func buzz(from old: AgentMood, to new: AgentMood, lostLink: Bool) -> (buzz: Buzz?, lostLink: Bool) {
        if new == .notConnected { return (nil, true) }
        if new == .waiting, old != .waiting { return (.warning, lostLink) }
        if lostLink, new == .idle || new == .warmingUp || new == .working { return (.success, false) }
        return (nil, lostLink)
    }
}

// MARK: - Colors

enum AgentMarkColor {
    static let away = Color(uiColor: adaptive(light: UIColor(red: 0.45, green: 0.36, blue: 0.78, alpha: 1),
                                              dark: UIColor(red: 0.66, green: 0.59, blue: 0.92, alpha: 1)))
    static let danger = Color(uiColor: adaptive(light: UIColor(red: 0.84, green: 0.30, blue: 0.14, alpha: 1),
                                                dark: UIColor(red: 1.0, green: 0.45, blue: 0.30, alpha: 1)))
    static let working = Color(uiColor: adaptive(light: UIColor(red: 0.22, green: 0.47, blue: 0.75, alpha: 1),
                                                 dark: UIColor(red: 0x7F / 255, green: 0xB2 / 255, blue: 0xE5 / 255, alpha: 1)))

    static func color(for mood: AgentMood, channel: Color) -> Color {
        switch mood {
        case .idle: Theme.online
        case .warmingUp: Theme.online.opacity(0.6)
        case .connecting: Theme.textSecondary
        case .working: working
        case .waiting: Theme.warning
        case .notConnected: away
        case .error: danger
        case .listening, .speaking: channel
        }
    }

    private static func adaptive(light: UIColor, dark: UIColor) -> UIColor {
        UIColor { $0.userInterfaceStyle == .dark ? dark : light }
    }
}

// MARK: - Pose

struct AgentPose {
    var mood: AgentMood
    var mouth: CGFloat
    var eyeOpen: CGFloat
    var blink: CGFloat
    var focus: CGFloat
    var sag: CGFloat
    var alert: CGFloat
    var lookX: CGFloat
    var lookY: CGFloat
    var phase: CGFloat
    var hop: CGFloat
    var level: CGFloat
    var color: Color
    var lineWidth: CGFloat
    var size: CGFloat
}

struct AgentPoseVector: VectorArithmetic {
    var values: SIMD16<Double>

    init(values: SIMD16<Double>) { self.values = values }

    static let mouth = 0, eyeOpen = 1, focus = 2, sag = 3, alert = 4, lookY = 5
    static let lean = 6, lift = 7, red = 8, green = 9, blue = 10, opacity = 11

    init(_ mood: AgentMood, color: Color, in environment: EnvironmentValues) {
        var v = SIMD16<Double>.zero
        let target = AgentPoseVector.target(mood)
        v[Self.mouth] = target.mouth
        v[Self.eyeOpen] = target.eyeOpen
        v[Self.focus] = target.focus
        v[Self.sag] = target.sag
        v[Self.alert] = target.alert
        v[Self.lookY] = target.lookY
        v[Self.lean] = target.lean
        v[Self.lift] = target.lift
        let resolved = color.resolve(in: environment)
        v[Self.red] = Double(resolved.linearRed)
        v[Self.green] = Double(resolved.linearGreen)
        v[Self.blue] = Double(resolved.linearBlue)
        v[Self.opacity] = Double(resolved.opacity)
        values = v
    }

    subscript(_ index: Int) -> Double { values[index] }

    var color: Color {
        Color(Color.Resolved(colorSpace: .sRGBLinear,
                             red: Float(values[Self.red]), green: Float(values[Self.green]),
                             blue: Float(values[Self.blue]), opacity: Float(values[Self.opacity])))
    }

    static func target(_ mood: AgentMood)
        -> (mouth: Double, eyeOpen: Double, focus: Double, sag: Double, alert: Double,
            lookY: Double, lean: Double, lift: Double) {
        switch mood {
        case .idle: (1, 1, 0, 0, 0, 0, 0, 0)
        case .warmingUp: (0, 0.45, 0, 0, 0, 0, 0, 0)
        case .connecting: (0.35, 1, 0, 0, 0, 0, 0, 0)
        case .working: (0, 0.55, 1, 0, 0, 0, 0, 0)
        case .waiting: (0.4, 1.3, 0, 0, 1, -0.3, 6, 0)
        case .notConnected: (-1, 0.8, 0, 1, 0, 1, 0, -2)
        case .error: (-0.3, 1, 0, 0, 0, 0, 0, 0)
        case .listening: (0.5, 1, 0, 0, 0, 0, 0, 0)
        case .speaking: (0.3, 1, 0, 0, 0, 0, 0, 0)
        }
    }

    static var zero: AgentPoseVector { AgentPoseVector(values: .zero) }
    static func + (lhs: AgentPoseVector, rhs: AgentPoseVector) -> AgentPoseVector {
        AgentPoseVector(values: lhs.values + rhs.values)
    }
    static func - (lhs: AgentPoseVector, rhs: AgentPoseVector) -> AgentPoseVector {
        AgentPoseVector(values: lhs.values - rhs.values)
    }
    mutating func scale(by rhs: Double) { values *= rhs }
    var magnitudeSquared: Double { (values * values).sum() }
}

// MARK: - One frame

struct AgentMarkFrame: View, Animatable {
    var style: AgentMarkStyle
    var mood: AgentMood
    var vector: AgentPoseVector
    var level: CGFloat
    var size: CGFloat
    var time: TimeInterval
    var sinceChange: TimeInterval
    var animated: Bool
    var badge: Bool
    var workingDots = false

    var animatableData: AgentPoseVector {
        get { vector }
        set { vector = newValue }
    }

    var body: some View {
        Canvas { context, canvasSize in
            draw(in: &context, canvas: canvasSize)
        }
        .frame(width: size, height: size)
    }

    private var unit: CGFloat { size / 28 }

    func pose() -> AgentPose {
        let loops = AgentMarkLoops(mood: mood, time: time, sinceChange: sinceChange, animated: animated)
        return AgentPose(
            mood: mood,
            mouth: vector[AgentPoseVector.mouth],
            eyeOpen: vector[AgentPoseVector.eyeOpen],
            blink: loops.blink,
            focus: vector[AgentPoseVector.focus],
            sag: min(1, vector[AgentPoseVector.sag] + loops.droop * 0.25),
            alert: vector[AgentPoseVector.alert],
            lookX: loops.lookX,
            lookY: vector[AgentPoseVector.lookY],
            phase: loops.phase,
            hop: loops.hop,
            level: mood == .listening || mood == .speaking ? min(1, max(0, level)) : 0,
            color: vector.color,
            lineWidth: max(1.5, size * 0.09),
            size: size)
    }

    private func draw(in context: inout GraphicsContext, canvas: CGSize) {
        let pose = pose()
        let loops = AgentMarkLoops(mood: mood, time: time, sinceChange: sinceChange, animated: animated)
        let inner = size * 0.84
        var mark = context
        mark.translateBy(x: canvas.width / 2 + loops.shake * unit,
                         y: canvas.height / 2 - (vector[AgentPoseVector.lift] + loops.lift + loops.hop * 4) * unit)
        mark.rotate(by: .degrees(vector[AgentPoseVector.lean]))
        mark.scaleBy(x: loops.breath, y: loops.breath)
        mark.translateBy(x: -inner / 2, y: -inner / 2)
        if mood == .listening {
            let grow = 1 + 0.08 * pose.level
            let ring = CGRect(x: inner * (0.5 - 0.5 * grow), y: inner * (0.5 - 0.5 * grow),
                              width: inner * grow, height: inner * grow)
            mark.stroke(Path(ellipseIn: ring), with: .color(pose.color.opacity(0.25 + 0.6 * pose.level)),
                        lineWidth: max(1, pose.lineWidth * 0.6))
        }
        var drawn = pose
        drawn.size = inner
        style.drawing.draw(in: &mark, size: CGSize(width: inner, height: inner), pose: drawn)

        if workingDots, mood == .working {
            let dot = max(1.5, size * 0.07)
            for i in -1...1 {
                let center = CGPoint(x: canvas.width / 2 + CGFloat(i) * dot * 2.4, y: canvas.height - dot * 0.8)
                context.fill(Path(ellipseIn: CGRect(x: center.x - dot / 2, y: center.y - dot / 2,
                                                    width: dot, height: dot)),
                             with: .color(pose.color))
            }
        }
        if badge, mood == .waiting || mood == .error {
            let r = max(4, size * 0.17)
            let center = CGPoint(x: canvas.width - r, y: r)
            context.fill(Path(ellipseIn: CGRect(x: center.x - r, y: center.y - r, width: 2 * r, height: 2 * r)),
                         with: .color(pose.color))
            var bang = Path()
            bang.move(to: CGPoint(x: center.x, y: center.y - r * 0.5))
            bang.addLine(to: CGPoint(x: center.x, y: center.y + r * 0.1))
            context.stroke(bang, with: .color(Theme.background), style: StrokeStyle(lineWidth: r * 0.3, lineCap: .round))
            context.fill(Path(ellipseIn: CGRect(x: center.x - r * 0.16, y: center.y + r * 0.34,
                                                width: r * 0.32, height: r * 0.32)),
                         with: .color(Theme.background))
        }
    }
}

// MARK: - Loops

struct AgentMarkLoops {
    var breath: CGFloat = 1
    var blink: CGFloat = 0
    var lookX: CGFloat = 0
    var phase: CGFloat = 0
    var hop: CGFloat = 0
    var droop: CGFloat = 0
    var lift: CGFloat = 0
    var shake: CGFloat = 0

    init(mood: AgentMood, time t: TimeInterval, sinceChange: TimeInterval, animated: Bool) {
        guard animated else { return }
        switch mood {
        case .idle:
            breath = Self.breath(t, period: 3.2)
            blink = Self.blink(t)
        case .warmingUp:
            breath = Self.breath(t, period: 4.5)
        case .connecting:
            lookX = CGFloat(sin(2 * .pi * t / 1.2))
        case .working:
            phase = CGFloat((t / 0.9).truncatingRemainder(dividingBy: 1))
        case .waiting:
            hop = Self.hops(t)
            phase = CGFloat((t / 3).truncatingRemainder(dividingBy: 1))
        case .notConnected:
            let wave = (1 - cos(2 * .pi * t / 6)) / 2
            droop = CGFloat(wave)
            lift = -CGFloat(wave) * 1.5
        case .error:
            if sinceChange >= 0, sinceChange < 0.35 {
                let p = sinceChange / 0.35
                shake = CGFloat(4 * sin(2 * .pi * 3 * p) * (1 - p))
            }
        case .listening, .speaking:
            break
        }
    }

    static func breath(_ t: TimeInterval, period: Double) -> CGFloat {
        CGFloat(1 + 0.015 * (1 - cos(2 * .pi * t / period)))
    }

    static func blink(_ t: TimeInterval) -> CGFloat {
        let slotLength = 5.5
        let slot = (t / slotLength).rounded(.down)
        let noise = abs(sin(slot * 12.9898) * 43758.5453).truncatingRemainder(dividingBy: 1)
        let at = slot * slotLength + noise * 1.5
        let into = t - at
        guard into >= 0, into < 0.16 else { return 0 }
        return CGFloat(sin(.pi * into / 0.16))
    }

    static func hops(_ t: TimeInterval) -> CGFloat {
        let p = t.truncatingRemainder(dividingBy: 3)
        func hop(_ start: Double) -> Double {
            let x = p - start
            guard x >= 0, x < 0.42 else { return 0 }
            if x < 0.28 { return sin(.pi * x / 0.28) }
            return 0.4 * sin(.pi * (x - 0.28) / 0.14)
        }
        return CGFloat(max(hop(0), hop(0.45)))
    }
}

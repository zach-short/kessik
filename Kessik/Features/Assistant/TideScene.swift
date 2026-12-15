import SwiftUI

enum SceneWeather: String, CaseIterable {
    case clear = "Clear", clouds = "Clouds", rain = "Rain", snow = "Snow"
    static let key = "home.tide.weather"

    var symbol: String {
        switch self {
        case .clear: "sun.max"
        case .clouds: "cloud"
        case .rain: "cloud.rain"
        case .snow: "snowflake"
        }
    }
}

enum TideScene: String, CaseIterable {
    case harbor = "Harbor"
    case mesa = "Red Canyon"
    case lights = "Northern Lights"
    case grove = "Bamboo Grove"
    case skyline = "Midnight City"
    case coast = "Coral Bay"
    case hills = "Tuscany"
    case plain = "None"

    static let key = "home.tide.scene"
}

private func ink(_ hex: Int) -> Color {
    Color(red: Double(hex >> 16) / 255, green: Double(hex >> 8 & 255) / 255,
          blue: Double(hex & 255) / 255)
}

/// Local clock transitions. No location access or network request.
struct TideLight: Equatable {
    let day: Double
    let night: Double
    let dawn: Double

    init(date: Date, calendar: Calendar = .current) {
        let parts = calendar.dateComponents([.hour, .minute], from: date)
        self.init(hour: Double(parts.hour ?? 12) + Double(parts.minute ?? 0) / 60)
    }

    init(hour: Double) {
        func fade(_ start: Double, _ end: Double) -> Double {
            let t = min(1, max(0, (hour-start)/(end-start)))
            return t*t*(3-2*t)
        }
        day = fade(6.5, 9) - fade(16, 18.5)
        night = 1 - fade(4.75, 6.5) + fade(18.5, 21)
        dawn = hour < 12 ? max(0, 1 - day - night) : 0
    }

    /// Preserve the original sunset palette. The morning light is cooler than dusk.
    func tint(_ sunset: Int, day noon: Int, night midnight: Int) -> Color {
        func component(_ shift: Int) -> Double {
            let base = Double((sunset >> shift) & 255)
            let sun = Double((noon >> shift) & 255)
            let moon = Double((midnight >> shift) & 255)
            let value = base + (sun - base) * (day + dawn * 0.42) + (moon - base) * night
            return value / 255
        }
        return Color(red: component(16), green: component(8), blue: component(0))
    }
}

/// Home and its selected thumbnail share the clock. Other thumbnails stay still.
struct TideArtwork: View {
    let scene: TideScene
    var animate = false
    var weather = SceneWeather.clear
    var headerHeight: CGFloat?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled

    var body: some View {
        if scene != .plain {
            TimelineView(.everyMinute) { clock in
                TideFrame(scene: scene, light: TideLight(date: clock.date),
                          time: animate && !reduceMotion && !lowPower ? nil : 0, headerHeight: headerHeight,
                          weather: weather)
            }
            .onReceive(NotificationCenter.default.publisher(for: .NSProcessInfoPowerStateDidChange)) { _ in
                lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
            }
            .accessibilityHidden(true)
            .allowsHitTesting(false)
        }
    }
}

/// Only the middle canvas redraws with motion. A fixed time also renders a reproducible test frame.
struct TideFrame: View {
    let scene: TideScene
    let light: TideLight
    let time: TimeInterval?
    var headerHeight: CGFloat?
    var weather = SceneWeather.clear

    var body: some View {
        ZStack {
            layer { $0.background(scene) }
            if let time {
                layer { $0.motion(scene, time) }
            } else {
                TimelineView(.animation(minimumInterval: 1.0 / 15)) { tick in
                    layer { $0.motion(scene, tick.date.timeIntervalSinceReferenceDate) }
                }
            }
            layer { $0.foreground(scene) }
        }
        .clipped()
    }

    private func layer(_ draw: @escaping (Landscape) -> Void) -> some View {
        Canvas { context, size in
            // Keep the original 400 by 345 view at the same scale throughout the reveal.
            let height = max(1, min(headerHeight ?? size.height, size.height))
            let extra = (size.height / height - 1) * 345
            let sky = extra * 0.68
            context.scaleBy(x: size.width / 400, y: height / 345)
            context.translateBy(x: 0, y: sky)
            draw(Landscape(c: context, light: light, weather: scene == .plain ? .clear : weather,
                           skyDepth: sky, groundDepth: extra - sky))
        }
    }
}

/// Each pass starts and ends outside the 400 point frame, including the trailing birds.
struct TideFlight {
    let count: Int
    let lead: Double
    let altitude: Double
    let scale: Double

    init(time: Double) {
        let elapsed = time + 8
        let pass = floor(elapsed / 26)
        let age = elapsed - pass * 26
        let group = (Int(pass) % 4 + 4) % 4
        count = [3, 6, 2, 5][group]
        scale = [1, 0.77, 0.93, 0.83][group]
        lead = -40 + age * 23
        altitude = [171.0, 155, 166, 162][group] - age * 0.65 + 3*sin(age*0.44)
    }
}

private struct Landscape {
    var c: GraphicsContext
    let light: TideLight
    var weather = SceneWeather.clear
    let skyDepth: CGFloat
    let groundDepth: CGFloat
    private var bottom: CGFloat { 345 + groundDepth }
    private var reveal: CGFloat { min(1, skyDepth / 200) }

    typealias Point = (CGFloat, CGFloat)

    func background(_ scene: TideScene) {
        switch scene {
        case .harbor:
            sky([0x101d45,0x44528e,0xdf898a,0xffce8a], day: [0x104575,0x3279a8,0x7bcada,0xffe3b3],
                night: [0x060e27,0x152954,0x405f9d,0xb5a1b6], sun: (286,196), radius: 20)
            terrain.harbor()
        case .mesa:
            sky([0x371f49,0x884462,0xe8795f,0xffdf88], day: [0x183c65,0x387698,0x8dc3ca,0xffdbab],
                night: [0x0f102e,0x2a275c,0x644c87,0xd68681], sun: (138,208), radius: 24)
        case .lights:
            sky([0x080f2a,0x132547,0x254e74,0x74b7be], day: [0x103555,0x265676,0x5b97ae,0xd4ebdb],
                night: [0x050d25,0x102142,0x204767,0x6fabb6], sun: (313,174), radius: 14)
            band([0x9ad0db,0x5d83ae,0x142649], from: 245)
            reflection(251, at: 263, color: ink(0xffcb73), width: 20, length: groundDepth*0.74)
        case .grove:
            sky([0x082d37,0x175155,0x52877b,0xc9daa8], day: [0x104053,0x286563,0x87b598,0xfff0be],
                night: [0x031729,0x133843,0x235e69,0x75ab9e], sun: (227,206), radius: 20)
            terrain.grove()
        case .skyline:
            sky([0x080e28,0x201c50,0x585895,0xe39799], day: [0x193153,0x385982,0x839fc6,0xffebcf],
                night: [0x070c23,0x1b1748,0x4f498a,0xbb748f], sun: (107,188), radius: 22)
            skyline()
        case .coast:
            sky([0x092c4b,0x125375,0x2585a0,0xffd991], day: [0x064569,0x127e9b,0x43c3cc,0xffeec2],
                night: [0x05152b,0x0a3151,0x246284,0x88b4ba], sun: (271,202), radius: 18)
            terrain.coast()
        case .hills:
            sky([0x263754,0x485775,0xbb7c74,0xffd387], day: [0x123459,0x426a98,0x93c6d1,0xffecbd],
                night: [0x0b1126,0x222f56,0x486894,0xd69a88], sun: (125,203), radius: 23)
        case .plain: break
        }
    }

    private var terrain: Landscape {
        var art = self
        art.c.addFilter(.colorMultiply(Color(red: 1 - 0.58*light.night - 0.08*light.day,
                                              green: 1 - 0.36*light.night, blue: 1)))
        return art
    }

    func foreground(_ scene: TideScene) {
        switch scene {
        case .harbor: terrain.shore()
        case .mesa: terrain.mesa()
        case .lights: lights()
        case .skyline: bridge()
        case .coast: terrain.beach()
        case .hills: terrain.hills()
        case .grove, .plain: break
        }
    }

    private func sky(_ evening: [Int], day: [Int], night: [Int], sun: Point, radius: CGFloat) {
        let colors = evening.indices.map { light.tint(evening[$0], day: day[$0], night: night[$0]) }
        let stops = zip(colors, [0.0,0.52,0.80,1.0]).map { Gradient.Stop(color: $0, location: $1) }
        let zenith = CGPoint(x: 0, y: -skyDepth)
        c.fill(Path(CGRect(x: 0, y: -skyDepth, width: 400, height: skyDepth+bottom)), with:
                .linearGradient(Gradient(stops: stops), startPoint: zenith, endPoint: CGPoint(x: 0,y: 236)))
        if weather == .clear || weather == .clouds {
            stars(130, height: 183)
            if skyDepth > 0 { highSky() }
        }
        let x = sun.0, y = sun.1 - light.day*16 - light.night*10 - skyDepth*0.32
        let glow = light.tint(0xffdea2, day: 0xfffbcd, night: 0x96cfff)
        let disc = light.tint(0xfff3c9, day: 0xffffee, night: 0xe4f3ff)
        defer { cloudCover() }
        guard weather == .clear || weather == .clouds else { return }
        halo(x,y,97-32*light.night,glow.opacity(0.7-0.32*light.night))
        dot(x,y,radius*(1-0.29*light.night),disc)
        if light.night > 0 {
            dot(x+3,y-3,radius*0.16,Color.blue.opacity(0.06*light.night))
            dot(x-4,y+4,radius*0.09,Color.blue.opacity(0.08*light.night))
        }
    }


    private func highSky() {
        // A diagonal band of starlight. Anchor the stars in world coordinates as the sky opens.
        let night = light.night * reveal
        if night > 0 {
            for i in 1...34 {
                let x = noise(i+56)*490-45
                let y = 18-x*0.77 + 84*(noise(i+388)-0.5)
                halo(x,y,42+noise(i)*61,ink(i%2 == 0 ? 0xa9afff : 0x73bfdc).opacity(0.029*night))
            }
            for i in 1...580 {
                let x = noise(i+1500)*400
                let spread = noise(i+713)+noise(i+1230)-1
                let y = 18-x*0.77+spread*101
                dot(x,y,0.2+noise(i)*0.49,.white.opacity(night*(0.12+noise(i+371)*0.52)))
            }
        }
        for i in 1...240 {
            let x = noise(i+300)*400, y = -noise(i+900)*480
            let alpha = (0.24+noise(i+600)*0.64)*(1-light.day)
            if i%31 == 0 { halo(x,y,9,ink(0xb4ddff).opacity(alpha*0.42)) }
            dot(x,y,0.32+noise(i)*0.75,.white.opacity(alpha))
        }
        // High cirrus picks up the warm light near the horizon.
        var haze = self
        haze.c.opacity = reveal * (1-light.night) * 0.24
        for i in 1...12 {
            let x = noise(i)*550-130, y = 102-noise(i+66)*300
            let w = 67+noise(i+842)*130
            haze.ribbon(0xfff6dd, [(x,y),(x+w*0.7,y-13),(x+w,y-9),(x+w*0.4,y-4),(x,y)])
        }
    }

    private func cloudCover() {
        guard weather != .clear else { return }
        let mist = light.tint(0x978fa4, day: 0xb5c6d0, night: 0x39496a)
        let overcast = weather != .clouds
        let gradient = Gradient(colors: [ink(0x1c283f).opacity(overcast ? 0.5 : 0.12),
                                         mist.opacity(overcast ? 0.42 : 0.08), .clear])
        c.fill(Path(CGRect(x: 0, y: -skyDepth, width: 400, height: 240+skyDepth)),
               with: .linearGradient(gradient, startPoint: CGPoint(x: 0, y: -skyDepth), endPoint: CGPoint(x: 0, y: 240)))
    }

    private func weatherMotion(_ time: Double) {
        guard weather != .clear else { return }
        let mist = light.tint(0xb8a6b4, day: 0xdce6ed, night: 0x55678a)
        var cloud = self
        cloud.c.translateBy(x: 0, y: -skyDepth*0.55)
        cloud.c.scaleBy(x: 1, y: 0.29+skyDepth/1350)
        for i in 1...16 {
            let travel = noise(i)*700 + time*(1.4+noise(i+70))
            let x = travel.truncatingRemainder(dividingBy: 700) - 150
            cloud.halo(x, 285+noise(i+43)*225, 62+noise(i+70)*85, mist.opacity(0.32))
        }
        guard weather == .rain || weather == .snow else { return }
        let snow = weather == .snow
        // Tile the same falling particles vertically so opening the view never rewinds them.
        for i in 1...56 {
            let depth = noise(i+100)
            let rate = (snow ? 12.0 : 116.0) * (0.7 + depth)
            let phase = (noise(i+50)*360 + time*rate).truncatingRemainder(dividingBy: 360) - 10
            for y in stride(from: phase-720, through: bottom+12, by: 360) where y >= -skyDepth-10 {
                let drift = snow ? 0.14*y + 6*sin(time*0.55+Double(i)) : 0.11*y
                let x = (noise(i)*416 + drift + 416).truncatingRemainder(dividingBy: 416) - 8
                if snow {
                    dot(x, y, 0.65+depth, .white.opacity(0.24+depth*0.38))
                } else {
                    var drop = Path()
                    drop.move(to: CGPoint(x: x, y: y))
                    let length = 5+depth*5
                    drop.addLine(to: CGPoint(x: x-0.11*length, y: y-length))
                    c.stroke(drop, with: .color(.white.opacity(0.12+depth*0.20)), lineWidth: 0.75)
                }
            }
        }
    }

    func motion(_ scene: TideScene, _ time: TimeInterval) {
        defer { weatherMotion(time) }
        switch scene {
        case .harbor:
            ripples(time, y: 238, depth: 72+groundDepth, reflection: 286)
            terrain.farBanks()
            let pulse = pow((1 + sin(time*1.25)) / 2, 4)
            halo(315,231,10 + 5*pulse,ink(0xffdf91).opacity(0.3 + 0.66*pulse))
            boat(time)
            birds(time)
        case .mesa, .hills:
            // Thin clouds travel with the wind. Their ends clear the frame before wrapping.
            var cloud = self
            cloud.c.opacity = 0.39 - 0.17*light.night
            for i in 0..<4 {
                let offset = scene == .mesa ? 0.0 : 57.0
                let travel = time*(1.1+noise(i)*1.4) + Double(i)*162 + 185 + offset
                let x = travel.truncatingRemainder(dividingBy: 640) - 160
                let y = 150 + noise(i+30)*34
                let w = 72+noise(i+12)*68
                cloud.ribbon(0xffebce, [(x,y),(x+w*0.4,y-7),(x+w,y+1),(x+w*0.6,y+4),(x,y)])
            }
            birds(time + (scene == .mesa ? 5 : 34))
        case .lights:
            if skyDepth > 0 {
                var veil = self
                veil.c.opacity = 0.48*reveal
                veil.c.translateBy(x: 400, y: -skyDepth*0.4)
                veil.c.scaleBy(x: -1, y: 1)
                veil.aurora(time+14)
            }
            aurora(time)
            // Scatter the light from the curtain across the lake, behind the snow banks.
            for i in 1...74 {
                let x = 65 + noise(i)*270
                let d = noise(i+90)
                let y = 259 + d*(62+groundDepth)
                let glow = auroraGlow(x, time) * (1-d) * (1-0.7*light.day)
                let wave = sin(y*0.5-time*1.3+x*0.08)
                let rect = CGRect(x: x+wave*2, y: y, width: 4+d*12, height: 0.7+d)
                c.fill(Path(rect), with: .color(ink(0x80ffe0).opacity(glow*(0.34+0.18*wave))))
            }
        case .grove:
            terrain.bamboo(time)
            for i in 1...29 {
                let phase = time*(0.35+0.37*noise(i))+Double(i)
                let x = 400*noise(i+31)+5*sin(phase)
                let y = 211+noise(i+400)*108+3*cos(phase*0.7)
                let blink = (0.60 + 0.38*sin(phase*1.65))*(1 - 0.68*light.day)
                halo(x,y,6,ink(0xffd770).opacity(blink*0.6))
                dot(x,y,1,ink(0xffedab).opacity(blink))
            }
        case .skyline:
            ripples(time, y: 270, depth: 48+groundDepth, reflection: nil)
            let flash = pow(0.5+0.5*cos(time*2.4), 8)
            halo(329,121,7,ink(0xff777a).opacity(flash*0.75))
            for i in 1...6 {
                let distance = (time*8+Double(i)*69).truncatingRemainder(dividingBy: 420)
                let x = (i % 2 == 0 ? distance : 420-distance) - 10
                let lamp = ink(i % 2 == 0 ? 0xffdea3 : 0xf98e68)
                let y = i % 2 == 0 ? 252.5 : 250.5
                halo(x,y,4,lamp.opacity(0.66))
                dot(x,y,1,lamp)
                dot(x + (i % 2 == 0 ? -3 : 3),y,0.7,lamp.opacity(0.75))
            }
        case .coast:
            ripples(time, y: 228, depth: 63+groundDepth*0.55, reflection: 271)
            terrain.surf(time)
        case .plain: break
        }
    }

    private func wavePhase(_ x: CGFloat, depth: CGFloat, time: Double) -> Double {
        0.076*x + 0.29*depth - time*1.44
    }

    private func ripples(_ time: Double, y: CGFloat, depth: CGFloat, reflection: CGFloat?) {
        for i in 1...(144+Int(groundDepth)) {
            let d = noise(i+200)*depth
            let x: CGFloat
            let color: Color
            if let reflection {
                x = i%3 == 0 ? reflection + (noise(i)-0.5)*(d+24) : 400*noise(i)
                color = light.tint(0xffedbb, day: 0xfaffff, night: 0xb6eaff)
            } else {
                x = CGFloat(Int(noise(i)*13)*31)+noise(i+150)*17
                color = ink(i%3 == 0 ? 0xffc27f : 0x9ea9f7)
            }
            let phase = wavePhase(x, depth: d, time: time)
            let wave = sin(phase)
            let glint = sin(phase*0.67 + time*2.2 + Double(i))
            let width = (3+12*noise(i+400))*(0.87+0.3*glint)
            let rect = CGRect(x: x+2.6*wave, y: y+d+0.75*wave, width: width, height: 0.36+noise(i+600))
            let alpha = reflection.map { abs(x-$0) < 22 ? 0.84 : 0.34 } ?? 0.64
            c.fill(Path(rect), with: .color(color.opacity(alpha*(0.64+0.36*glint))))
        }
    }

    private func auroraGlow(_ x: CGFloat, _ time: Double) -> Double {
        0.43 + 0.13*sin(x/48 - 0.36*time) + 0.08*cos(x/23 + 0.57*time)
    }

    private func aurora(_ time: Double) {
        let drift = 0.18*time
        for i in -1...201 {
            let x = Double(i)*2
            let fold = sin(x/68 + 0.47*sin(drift))*39 + sin(x/31 - drift)*17
            let height = 116 + fold*(1+reveal*0.65) - skyDepth*0.41
            let end = CGPoint(x: x, y: height)
            let lean = 28+11*sin(drift+x/96) + reveal*(200-x)*0.31
            let start = CGPoint(x: x+lean, y: height-113-noise(i)*20-skyDepth*0.62)
            var ray = Path()
            ray.move(to: start)
            ray.addLine(to: end)
            let glow = auroraGlow(x, time) + 0.15*noise(i)
            let green = ink(0x51ffcd).opacity(glow*(1-0.54*light.day))
            let violet = ink(0x9798ff).opacity(0.17+0.06*cos(drift+x/33))
            let grad = Gradient(stops: [.init(color: .clear, location: 0),
                                        .init(color: violet, location: 0.45),
                                        .init(color: green, location: 0.93),
                                        .init(color: .clear, location: 1)])
            c.stroke(ray, with: .linearGradient(grad, startPoint: start, endPoint: end), lineWidth: 2.18)
        }
    }

    private func farBanks() {
        shape(0x34395e, [(0,200),(20,202),(67,226),(115,236),(164,246),(192,247),(211,252),(0,256)])
        shape(0x34395e, [(400,211),(381,214),(358,228),(325,232),(310,242),(263,247),(400,249)])
    }

    private func boat(_ time: Double) {
        // Sample the same wave as the glints at the hull. Pitch peaks on the slope.
        let x = 208 + 2.6*sin(time*0.43)
        let phase = wavePhase(x, depth: 271-238, time: time)
        let y = 271 + 0.75*sin(phase)
        var hull = self
        hull.c.translateBy(x: x, y: y)
        hull.c.rotate(by: .radians(0.052*cos(phase)))
        hull.shape(0xfff1d5, [(1,-24),(1,-4),(-8,-4)])
        hull.shape(0xfff1d5, [(3,-20),(9,-5),(3,-5)])
        hull.shape(0x222946, [(-11,-3),(11,-3),(7,0),(-7,0)])
        for i in 1...5 {
            let d = CGFloat(i)
            let center = x + sin(phase+d*0.9)*d*0.55
            let w = 8-d
            let rect = CGRect(x: center-w, y: y+d*1.65, width: 2*w, height: 0.9)
            c.fill(Path(rect), with: .color(ink(0xffebc1).opacity(0.65-d*0.1)))
        }
    }

    private func birds(_ time: Double) {
        let flight = TideFlight(time: time)
        for i in 0..<flight.count {
            let rank = Double((i+1)/2)
            let side = i.isMultiple(of: 2) ? -1.0 : 1.0
            let phase = time*(0.8+0.2*noise(i)) + Double(i)*2.3
            let x = flight.lead - flight.scale*(rank*22+side*rank*3) + sin(phase)*2
            let y = flight.altitude + flight.scale*side*rank*9 + 1.4*cos(phase)
            let beat = sin(time*(9+noise(i+7)*2)+Double(i)*1.7)
            let flap = 0.5+0.5*sin(phase*0.7)
            let tip = -2.4 + flap*beat*5.2
            var bird = self
            bird.c.translateBy(x: x, y: y)
            let scale = flight.scale*(0.79+0.21*noise(i+1))
            bird.c.scaleBy(x: scale, y: scale)
            for sign: CGFloat in [-1,1] {
                bird.ribbon(0x383451, [(0,0),(sign*3,tip*0.6-2),(sign*8,tip),
                                       (sign*4,tip*0.6),(0,2)])
            }
        }
    }

    // Open the foreground along the ground plane. Leave the distant terrain and sky fixed.
    private func ground(_ points: [Point]) -> [Point] {
        points.map { x, y in
            (x, y + groundDepth * max(0, (y-253)/92))
        }
    }

    private func shape(_ color: Int, _ vertices: [Point]) {
        var path = Path()
        path.addLines(vertices.map { CGPoint(x: $0.0, y: $0.1) })
        path.closeSubpath()
        c.fill(path, with: .color(ink(color)))
    }

    private func water(_ colors: [Int], day: [Int], night: [Int], from y: CGFloat) {
        let stops = colors.indices.map { light.tint(colors[$0], day: day[$0], night: night[$0]) }
        c.fill(Path(CGRect(x: 0, y: y, width: 400, height: bottom-y)), with:
                .linearGradient(Gradient(colors: stops), startPoint: CGPoint(x: 0, y: y),
                                endPoint: CGPoint(x: 0, y: bottom)))
    }

    private func band(_ colors: [Int], from y: CGFloat = 0) {
        c.fill(Path(CGRect(x: 0, y: y, width: 400, height: bottom - y)), with:
                .linearGradient(Gradient(colors: colors.map(ink)), startPoint: CGPoint(x: 0, y: y),
                                endPoint: CGPoint(x: 0, y: bottom)))
    }

    private func dot(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat, _ color: Color) {
        c.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: 2*r, height: 2*r)), with: .color(color))
    }

    private func halo(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat, _ color: Color) {
        let bounds = CGRect(x: x-r, y: y-r, width: 2*r, height: 2*r)
        c.fill(Path(ellipseIn: bounds), with: .radialGradient(Gradient(colors: [color, color.opacity(0)]),
                                                             center: CGPoint(x: x, y: y), startRadius: 0, endRadius: r))
    }

    /// Stable seeds keep each tree and reflection in the same place across frames.
    private func noise(_ index: Int) -> CGFloat {
        let value = sin(CGFloat(index) * 71.324) * 13924.23
        return value - floor(value)
    }

    private func stars(_ count: Int, height: CGFloat) {
        for i in 1...count {
            dot(noise(i) * 400, noise(i+300) * height, 0.3 + noise(i+600) * 0.65,
                .white.opacity((0.22 + 0.6 * noise(i+900)) * (0.42 + 0.58*light.night) * (1-light.day)))
        }
    }

    private func pines(_ color: Int, _ a: Point, _ b: Point, _ height: CGFloat, _ count: Int) {
        var path = Path()
        // Rectangles wind opposite to the crowns. Fill separately to keep overlaps solid.
        var trunks = Path()
        for i in 0..<count {
            let t = (CGFloat(i) + noise(i)) / CGFloat(count)
            let x = a.0 + (b.0 - a.0) * t
            let y = a.1 + (b.1 - a.1) * t
            let h = height * (0.14 + 0.86 * noise(i+Int(a.1))) * (1 - t * 0.54)
            let w = h * 0.19
            path.move(to: CGPoint(x: x, y: y-h))
            for (dx, dy): Point in [(-0.51,0.57),(-0.28,0.61),(-0.78,0.31),(-0.5,0.34),
                                     (-1,0.05),(0,0.09),(1,0.05),(0.48,0.34),(0.78,0.29),
                                     (0.29,0.63),(0.52,0.57)] {
                path.addLine(to: CGPoint(x: x+w*dx, y: y-h*dy))
            }
            path.closeSubpath()
            trunks.addRect(CGRect(x: x-0.04*h, y: y-0.14*h, width: 0.08*h, height: h*0.18))
        }
        c.fill(trunks, with: .color(ink(color)))
        c.fill(path, with: .color(ink(color)))
    }

    func harbor() {
        shape(0xfbb590, [(0,168),(61,166),(92,169),(152,172),(0,171)])
        shape(0xffc598, [(205,187),(259,185),(316,189),(235,189)])
        shape(0xb07680, [(0,191),(50,188),(93,212),(136,208),(167,196),(190,200),(215,213),(227,214),(241,209),(296,219),(322,204),(400,193),(400,242),(0,242)])
        shape(0x805d7e, [(0,178),(51,183),(85,195),(120,213),(153,218),(182,226),(205,228),(237,241),(0,241)])
        shape(0x785975, [(400,177),(356,193),(330,202),(323,200),(296,211),(284,221),(267,226),(238,228),(201,240),(400,240)])
        shape(0x604f72, [(0,172),(15,175),(42,187),(57,197),(127,226),(152,228),(192,242),(0,242)])
        shape(0x604f72, [(400,195),(377,199),(358,209),(341,214),(327,224),(293,230),(229,243),(400,248)])
        water([0xffcb88,0xa66b84,0x53416c,0x222946], day: [0x94dada,0x5298ba,0x2f6784,0x183951],
              night: [0x8c9ae4,0x475f9a,0x263a6e,0x172041], from: 238)
        reflection(286, at: 240, color: light.tint(0xffca75, day: 0xd7feff, night: 0xb9ceff),
                   width: 41, length: groundDepth+55)
    }

    private func closeTrees(_ color: Int) {
        guard groundDepth > 0 else { return }
        let edge = bottom-24
        var trees = self
        trees.c.opacity = reveal
        trees.shape(color, [(0,edge-35),(123,edge-7),(132,bottom),(0,bottom)])
        trees.shape(color, [(400,edge-29),(322,edge-15),(304,bottom),(400,bottom)])
        trees.pines(color,(0,edge-28),(122,edge-3),groundDepth*1.37,26)
        trees.pines(color,(400,edge-19),(328,edge-11),groundDepth*1.64,12)
        trees.ribbon(color, [(0,edge-42),(53,edge-18),(132,edge-8),(212,bottom+8),(328,edge-12),
                       (374,edge-22),(400,edge-35),(400,bottom),(400,bottom),(204,bottom),(0,bottom)])
    }

    // Reflected light breaks into wider horizontal fragments nearer the viewer.
    private func reflection(_ x: CGFloat, at y: CGFloat, color: Color, width: CGFloat, length: CGFloat) {
        guard groundDepth > 0 else { return }
        for i in 1...140 {
            let d = noise(i+Int(x))
            let w = width*(0.2+0.8*d)
            let center = x + (noise(i+20)-noise(i+840))*w
            let rect = CGRect(x: center-w*0.3, y: y+d*length, width: w*0.6, height: 0.55+d*1.45)
            c.fill(Path(rect), with: .color(color.opacity(reveal*(1-d)*0.32)))
        }
    }

    private func shore() {
        pines(0x34395e,(0,206),(110,238),17,84)
        pines(0x34395e,(400,213),(321,237),16,64)
        shape(0x222946, [(400,228),(364,246),(324,258),(298,259),(262,268),(400,272)])
        shape(0x222946, [(0,232),(40,247),(83,258),(113,262),(135,274),(179,278),(0,288)])
        pines(0x222946,(0,236),(127,271),26,102)
        pines(0x222946,(401,234),(326,260),28,64)
        shape(0x222946, [(310,260),(313,232),(318,232),(320,260)])
        shape(0x222946, [(309,235),(309,229),(315,225),(321,229),(321,235)])
        shape(0xffdf91, [(312,230),(318,230),(318,233),(312,233)])
        let near = bottom-34
        ribbon(0x141d33, [(0,260),(78,297),(147,315),(62,328),(27,near),
                          (144,bottom+8),(312,near),(373,near-29),(274,305),
                          (344,289),(400,242),(400,bottom),(400,bottom),(200,bottom),(0,bottom)])
        shape(0x141d33, [(0,260),(126,300),(148,315),(0,304)])
        pines(0x141d33,(0,266),(121,301),79,44)
        shape(0x141d33, [(400,252),(301,297),(295,303),(400,290)])
        pines(0x141d33,(401,258),(302,301),90,48)
        closeTrees(0x0a1426)
    }

    func mesa() {
        shape(0xe58450, ground([(0,242),(155,218),(195,216),(202,195),(221,195),(226,213),(301,220),(400,216),(400,345),(0,345)]))
        shape(0xb45246, ground([(0,187),(11,193),(20,215),(57,226),(131,234),(194,237),(228,223),(248,219),(257,202),(262,171),(301,170),(304,192),(311,197),(314,209),(321,193),(325,182),(331,183),(337,204),(367,211),(400,215),(400,345),(0,345)]))
        shape(0x8b4149, [(273,174),(301,170),(304,192),(311,197),(314,209),(321,193),(325,182),(331,183),(337,204),(367,211),(400,215),(400,245),(210,238),(261,225),(275,204)])
        shape(0x743146, ground([(0,170),(25,174),(30,194),(36,201),(37,210),(48,217),(54,188),(68,189),(71,214),(83,224),(106,235),(153,246),(220,255),(400,252),(400,345),(0,345)]))
        shape(0x55253d, ground([(0,253),(115,259),(217,262),(280,250),(352,228),(365,213),(380,211),(400,199),(400,345),(0,345)]))
        ribbon(0xffb979, ground([(156,242),(265,244),(186,253),(137,258),(239,263),
                                (358,271),(196,291),(116,302),(121,322),(21,323),(112,296),
                                (143,289),(213,282),(340,269),(216,266),(119,259),(182,252),
                                (251,245),(156,242)]))
        shape(0x281c35, ground([(0,241),(53,257),(95,273),(137,298),(175,314),(243,306),(289,285),(331,270),(400,247),(400,345),(0,345)]))
        for (x,y): Point in [(54,266),(349,274),(375,262)] {
            let h: CGFloat = x == 349 ? 35 : 55
            let y = y + groundDepth * max(0, (y-253)/92)
            var cactus = Path()
            cactus.move(to: CGPoint(x:x,y:y))
            cactus.addLine(to: CGPoint(x:x,y:y-h))
            for sign: CGFloat in [-1,1] {
                let level = y-h*(sign == 1 ? 0.32 : 0.55)
                cactus.move(to: CGPoint(x:x,y:level))
                cactus.addQuadCurve(to: CGPoint(x:x+sign*10,y:level-h*0.28),
                                    control: CGPoint(x:x+sign*11,y:level))
            }
            c.stroke(cactus, with: .color(ink(0x281c35)), style: StrokeStyle(lineWidth: h*0.095,lineCap: .round))
        }
    }

    func lights() {
        shape(0x467696, [(0,227),(59,186),(108,216),(151,172),(184,208),(215,196),(247,218),(280,204),(350,224),(400,192),(400,245),(0,245)])
        shape(0xb6ecec, [(112,212),(151,172),(184,208),(158,188),(156,197),(148,184),(133,204),(134,195)])
        shape(0x274666, [(0,164),(51,201),(89,216),(134,227),(181,213),(206,225),(275,199),(299,223),(350,206),(400,181),(400,245),(0,245)])
        pines(0x203c54,(0,246),(400,247),44,320)
        shape(0xb1d8e2, [(0,239),(89,252),(177,244),(272,249),(400,233),(400,265),(317,264),(188,257),(42,269),(0,262)])
        shape(0x162742, [(228,255),(228,236),(244,224),(274,224),(287,236),(287,255)])
        shape(0xe2f6fa, [(220,239),(243,219),(276,219),(292,237),(259,237),(244,225),(227,239)])
        shape(0xffd17b, [(237,240),(246,240),(246,249),(237,249)])
        shape(0xffd17b, [(266,241),(277,241),(277,247),(266,247)])
        halo(242,245,24,ink(0xffbb64).opacity(0.75 - 0.52*light.day))
        let edge = bottom-42
        ribbon(0x101f38, [(0,248),(77,271),(132,291),(74,297),(46,edge-11),
                          (178,bottom+26),(355,edge),(377,331),(265,311),
                          (354,274),(400,248),(400,bottom),(400,bottom),(200,bottom),(0,bottom)])
        ribbon(0x7199ba, [(265,311),(318,289),(353,277),(323,302),(265,311)])
        shape(0x101f38, [(0,247),(125,282),(131,291),(0,294)])
        pines(0x101f38,(0,253),(124,285),94,41)
        shape(0x101f38, [(400,246),(299,289),(276,305),(400,294)])
        shape(0x101f38, [(400,246),(303,288),(296,298),(400,290)])
        pines(0x101f38,(400,252),(304,292),96,32)
        closeTrees(0x081528)
    }
}


// The newer scenes use the same coordinate space as Harbor. Curves share one drawing primitive.
private extension Landscape {
    func ribbon(_ color: Int, _ points: [Point]) {
        var path = Path()
        path.move(to: CGPoint(x: points[0].0, y: points[0].1))
        for i in stride(from: 1, to: points.count - 1, by: 2) {
            path.addQuadCurve(to: CGPoint(x: points[i+1].0, y: points[i+1].1),
                              control: CGPoint(x: points[i].0, y: points[i].1))
        }
        path.closeSubpath()
        c.fill(path, with: .color(ink(color)))
    }

    func grove() {
        ribbon(0x739679, ground([(0,207),(35,169),(108,218),(195,266),(296,216),(360,170),(400,184),
                          (409,238),(400,265),(205,290),(0,269)]))
        ribbon(0x508071, ground([(0,221),(55,199),(145,252),(198,264),(277,245),(367,198),(400,227),
                          (430,278),(385,307),(204,306),(0,299)]))
        ribbon(0xbdd4af, ground([(10,259),(86,250),(201,261),(263,270),(361,244),(337,275),(49,287)]))
        ribbon(0x346b5d, ground([(0,220),(69,241),(129,271),(194,293),(265,264),(317,243),(400,226),
                          (423,293),(400,345),(160,357),(0,345)]))
        ribbon(0x194d47, ground([(0,241),(147,304),(257,287),(355,268),(400,233),(421,297),(400,345),(200,365),(0,345)]))
        ribbon(0x9cb697, ground([(144,321),(160,295),(224,286),(273,278),(203,265),(306,276),(243,291),(178,309),(201,345)]))
        for i in 1...27 {
            let right = i % 2 == 0
            let x = right ? 400 - noise(i)*71 : noise(i)*71
            let slope: CGFloat = (right ? -1 : 1) * (10 + noise(i+88)*41)
            let y = 242 + min(x,400-x)*0.46
            let w = 1 + 2*noise(i+30)
            let green = i < 16 ? 0x3d7365 : 0x245648
            shape(green, [(x-w,y),(x+slope-w/2,-skyDepth),(x+slope+w/2,-skyDepth),(x+w,y)])
        }
    }

    private func bamboo(_ time: Double) {
        let jade = 0x0d3835
        for (x,dx): Point in [(13,24),(48,-21),(78,-37),(351,39),(386,-19)] {
            let w: CGFloat = 6
            shape(jade, [(x-w,bottom),(x+dx-w*0.65,-skyDepth),(x+dx+w*0.65,-skyDepth),(x+w,bottom)])
            for j in -Int(skyDepth/47)-1...Int(bottom/47) {
                let y = CGFloat(j)*47 + x.truncatingRemainder(dividingBy: 21)
                if y > 104 && y < 193 { continue }
                let center = x+dx*(bottom-y)/(bottom+skyDepth)
                shape(0x538571, [(center-w-1,y),(center+w+1,y-1),(center+w,y+1),(center-w,y+2)])
                let d: CGFloat = x < 200 ? 1 : -1
                let end = center + d*(18+noise(j+Int(x))*34)
                ribbon(jade, [(center,y),(end,y-33),(end+d*18,y-22),(end,y-29),(center,y+3)])
                for k in 0..<5 {
                    let length = (12+20*noise(j*12+k))*d
                    let gust = sin(time*1.18-center*0.023+y*0.009)
                    let flutter = sin(time*2.6+Double(k)+y)
                    let lift = CGFloat(k-2)*10 + 3*gust + 1.2*flutter
                    ribbon(jade, [(end,y-23),(end+length*0.6,y-31+lift*0.4),(end+length,y-20+lift),
                                  (end+length*0.42,y-21+lift*0.4),(end,y-23)])
                }
            }
        }
        ribbon(0x0d3835, ground([(0,251),(95,278),(161,335),(294,337),(400,248),(420,320),(400,345),(200,355),(0,345)]))
    }

    func skyline() {
        shape(0xbb8fa7, [(51,201),(95,198),(138,202),(169,205),(54,204)])
        let river = 270
        for layer in 0...2 {
            let width = 12 + layer*4
            let color = [0x625887,0x343762,0x181e40][layer]
            for i in 0...400/width {
                let x = i*width
                let seed = i+220*layer+6
                let edge = abs(10 - x/20)
                var y = 234 + layer*11 - Int(noise(seed) * CGFloat(25+5*edge))
                if layer == 1 && i == 20 {
                    y = 157
                    shape(color, [(325,158),(329,121),(331,158)])
                    dot(329,121,1,ink(0xff777a))
                }
                c.fill(Path(CGRect(x: x, y: y, width: width+1, height: river-y)), with: .color(ink(color)))
                c.fill(Path(CGRect(x: x+4, y: y-4, width: width-7, height: 5)), with: .color(ink(color)))
                for row in stride(from: y+4, to: river, by: 6) {
                    for col in stride(from: x+2, to: x+width-3, by: 4) {
                        let n = noise(row*333+col)
                        if n < 0.56 { continue }
                        let lit = n > 0.79 ? 0xffc381 : 0x82bbe6
                        c.fill(Path(CGRect(x: col, y: row, width: 2, height: 2)),
                               with: .color(ink(lit).opacity((0.25+0.28*Double(layer))*(1 - 0.72*light.day))))
                    }
                }
            }
        }
        water([0x655c91,0x2f3665,0x0c1431], day: [0x8294c9,0x537094,0x293556],
              night: [0x49447d,0x21315c,0x0c1431], from: CGFloat(river))
        for i in 1...24 {
            let color = ink(i%3 == 0 ? 0xffb875 : 0x999fff)
            reflection(noise(i)*400, at: 270, color: color.opacity(0.82-0.6*light.day),
                       width: 8+noise(i+70)*13, length: (groundDepth+48)*(0.27+noise(i+80)*0.73))
        }
    }

    private func bridge() {
        let bridge = 0x101530
        for x: CGFloat in [78,319] {
            shape(bridge, [(x-6,282),(x-3,193),(x+3,193),(x+6,282)])
            shape(bridge, [(x-10,282),(x-8,274),(x+8,274),(x+10,282)])
            dot(x,193,1.4,ink(0xff8f68))
        }
        var wires = Path()
        for i in -1...41 {
            let x = CGFloat(i)*10
            let y = x < 78 ? 196+(78-x)*0.6 : x > 319 ? 196+(x-319)*0.6 : 196+0.003*(x-78)*(319-x)
            if i == -1 { wires.move(to: CGPoint(x:x,y:y)) }
            wires.addLine(to: CGPoint(x:x,y:y))
            wires.addLine(to: CGPoint(x:x,y:254))
            wires.move(to: CGPoint(x:x,y:y))
            dot(x,252,1.1,ink(0xffdf81))
        }
        c.stroke(wires, with: .color(ink(bridge)), lineWidth: 1.1)
        shape(bridge, [(0,254),(400,254),(400,260),(0,260)])
        ribbon(0x090e24, [(0,283),(25,bottom-52),(163,bottom-37),(302,bottom-18),(400,bottom-71),
                          (400,bottom),(400,bottom),(200,bottom),(0,bottom)])
        if groundDepth > 0 {
            var rail = self
            rail.c.opacity = reveal
            for x in stride(from: CGFloat(15), to: 410, by: 74) {
                rail.shape(0x070b1c, [(x,bottom),(x,bottom-68),(x+5,bottom-68),(x+5,bottom)])
            }
            rail.shape(0x070b1c, [(0,bottom-70),(400,bottom-70),(400,bottom-63),(0,bottom-63)])
        }
    }

    func coast() {
        shape(0xc5e6d7, [(105,177),(166,173),(198,175),(220,177)])
        shape(0xffdfab, [(231,198),(292,197),(349,199),(305,201)])
        shape(0x588d88, [(0,194),(45,176),(67,183),(78,176),(124,210),(192,222),(209,232),(0,232)])
        shape(0x296874, [(400,167),(386,183),(372,181),(359,197),(345,203),(338,220),(295,227),(400,235)])
        water([0x1a7582,0x39beb8,0xa5e6d0,0x318fa4], day: [0x127699,0x29b8bd,0xa1f3da,0x2289ab],
              night: [0x1c566d,0x116886,0x70bec6,0x197682], from: 228)
        reflection(271, at: 229, color: ink(0xffecac), width: 44, length: 62+groundDepth*0.36)
    }

    private func surf(_ time: Double) {
        // Foam advances at different times along the bay. Sand hides the landward edge.
        let left = 3*sin(time*0.83)
        let right = 3*sin(time*0.83-1.7)
        ribbon(0xe9f6df, ground([(0,249+left),(68,248+left),(117,271+left),
                                 (178,298+right),(314,285+right),(379,278+right),(400,282+right),
                                 (400,310),(200,320),(0,300),(0,249+left)]))
    }

    private func beach() {
        ribbon(0xf1c384, ground([(0,252),(60,250),(108,272),(163,302),(288,291),(364,280),(400,286),
                          (390,352),(213,355),(70,355),(0,340)]))
        ribbon(0xc58b62, ground([(0,264),(97,271),(158,315),(277,341),(400,294),(411,354),(201,356),(22,361),(0,335)]))
        let palm = 0x0b3843
        for (x,y): Point in [(74,203),(21,227),(354,202)] {
            let d: CGFloat = x > 200 ? -1 : 1
            let base = x-59*d
            ribbon(palm, [(base,bottom-7),(x-32*d,200),(x,y),(x-22*d,200),(base+19*d,bottom-7)])
            for i in 0...8 {
                let angle = CGFloat(i)*0.39
                let endX = x+cos(angle)*78
                let endY = y+35-sin(angle)*65
                let bow = x+cos(angle)*41
                let tip = endY-35+noise(i)*13
                ribbon(palm, [(x,y),(bow,tip),(endX,endY),(bow,tip+17),(x,y)])
                for k in 1...6 {
                    let t = CGFloat(k)/8
                    let sx = x*(1-t)*(1-t)+2*bow*t*(1-t)+endX*t*t
                    let sy = y*(1-t)*(1-t)+2*tip*t*(1-t)+endY*t*t
                    shape(palm, [(sx-3,sy),(sx+cos(angle)*5,sy+8+noise(k+i)*8),(sx+3,sy)])
                }
            }
        }
        ribbon(0x072e36, ground([(0,245),(30,259),(71,309),(108,345),(216,332),
                                 (319,322),(400,266),(400,345),(400,345),(210,345),(0,345)]))
    }

    func hills() {
        ribbon(0xaf7050, ground([(0,200),(84,189),(148,218),(211,236),(254,207),(337,176),(400,208),
                          (439,305),(230,345),(4,347),(0,311)]))
        ribbon(0x966041, ground([(0,209),(72,192),(185,231),(244,258),(345,208),(388,199),(400,202),
                          (429,344),(188,345),(22,345),(0,331)]))
        ribbon(0xd9a550, ground([(0,245),(91,207),(200,248),(306,280),(400,235),(420,346),(220,345),(12,353),(0,337)]))
        ribbon(0x9a8338, ground([(0,286),(89,290),(190,247),(333,193),(400,233),(420,356),(251,345),(10,347),(0,345)]))
        ribbon(0x5f6434, ground([(0,226),(98,215),(208,278),(291,330),(400,255),(429,345),(214,345),(45,349),(0,337)]))
        let olive = 0x313f2d
        for (x,y): Point in [(182,252),(205,242),(222,237),(236,232),(251,229),(311,222),(325,221),(345,224),(365,225),(384,230),(39,232),(68,230),(97,236)] {
            let top = y-18-25*noise(Int(x))
            let base = y + 4
            ribbon(olive, [(x,base),(x-8, y-7),(x,top),(x+8,y-7),(x,base)])
        }
        shape(0xf6cf86, [(260,226),(260,207),(277,197),(302,206),(302,223)])
        shape(0xa96839, [(281,223),(281,207),(302,207),(302,223)])
        shape(0x793b2f, [(256,208),(270,195),(292,195),(306,208),(280,208),(270,199)])
        shape(0x522f28, [(267,225),(267,215),(273,215),(273,225)])
        for x in [285,295] { c.fill(Path(CGRect(x:x,y:211,width:3,height:5)), with: .color(ink(0x57342b))) }
        ribbon(0xf2c478, ground([(271,224),(200,239),(272,247),(370,256),(206,297),(364,248),(261,249),(192,240),(271,224)]))
        // Furrows converge on the farm and follow the curve of the hillside.
        var field = self
        field.c.opacity = reveal * 0.55
        for i in 0..<10 {
            let x = CGFloat(i)*15
            field.ribbon(0x666a32, ground([(277+x*0.33,249),(281+x*0.73,269),(187+x*1.5,309),
                                            (293+x*0.73,269),(277+x*0.33,249)]))
        }
        ribbon(0x303f2f, ground([(0,274),(61,243),(209,289),(312,319),(400,254),(426,347),(229,345),(30,350),(0,340)]))
        shape(0x182e29, ground([(0,332),(240,330),(400,283),(400,345),(0,345)]))
        ribbon(0x182e29, ground([(0,284),(92,267),(175,305),(251,334),(400,273),(430,350),(180,345),(22,351),(0,345)]))
        for (x,h): Point in [(20,112),(47,86),(69,122),(365,91),(385,75)] {
            ribbon(0x182e29, [(x,296),(x-17,280),(x,296-h),(x+17,280),(x,296)])
        }
    }
}

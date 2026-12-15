import SwiftUI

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

/// One drawing for the full-width cover and the thumbnails. The horizon sits at 238 of 345.
struct TideArtwork: View {
    let scene: TideScene

    var body: some View {
        Canvas { context, size in
            context.scaleBy(x: size.width / 400, y: size.height / 345)
            let art = Landscape(c: context)
            switch scene {
            case .harbor: art.harbor()
            case .mesa: art.mesa()
            case .lights: art.lights()
            case .grove: art.grove()
            case .skyline: art.skyline()
            case .coast: art.coast()
            case .hills: art.hills()
            case .plain: break
            }
        }
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }
}

private struct Landscape {
    let c: GraphicsContext
    typealias Point = (CGFloat, CGFloat)

    private func shape(_ color: Int, _ vertices: [Point]) {
        var path = Path()
        path.addLines(vertices.map { CGPoint(x: $0.0, y: $0.1) })
        path.closeSubpath()
        c.fill(path, with: .color(ink(color)))
    }

    private func band(_ colors: [Int], from y: CGFloat = 0, to bottom: CGFloat = 345) {
        c.fill(Path(CGRect(x: 0, y: y, width: 400, height: bottom - y)), with:
                .linearGradient(Gradient(colors: colors.map(ink)), startPoint: CGPoint(x: 0, y: y),
                                endPoint: CGPoint(x: 0, y: bottom)))
    }

    private func dot(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat, _ color: Color) {
        c.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: 2*r, height: 2*r)), with: .color(color))
    }

    private func light(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat, _ color: Color) {
        let bounds = CGRect(x: x-r, y: y-r, width: 2*r, height: 2*r)
        c.fill(Path(ellipseIn: bounds), with: .radialGradient(Gradient(colors: [color, color.opacity(0)]),
                                                             center: CGPoint(x: x, y: y), startRadius: 0, endRadius: r))
    }

    /// Keep the stars, trees and water fixed when the view redraws.
    private func noise(_ index: Int) -> CGFloat {
        let value = sin(CGFloat(index) * 71.324) * 13924.23
        return value - floor(value)
    }

    private func stars(_ count: Int, height: CGFloat) {
        for i in 1...count {
            dot(noise(i) * 400, noise(i+300) * height, 0.3 + noise(i+600) * 0.65,
                .white.opacity(0.22 + 0.6 * noise(i+900)))
        }
    }

    private func pines(_ color: Int, _ a: Point, _ b: Point, _ height: CGFloat, _ count: Int) {
        var path = Path()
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
            path.addRect(CGRect(x: x-0.04*h, y: y-0.14*h, width: 0.08*h, height: h*0.18))
        }
        c.fill(path, with: .color(ink(color)), style: FillStyle(eoFill: false))
    }

    func harbor() {
        band([0x101d45, 0x29396f, 0x555993, 0xdf898a, 0xffce8a], to: 244)
        stars(67, height: 149)
        light(286,196,105,ink(0xffe0aa).opacity(0.8))
        dot(286,196,20,ink(0xfff4cd))
        shape(0xfbb590, [(0,168),(61,166),(92,169),(152,172),(0,171)])
        shape(0xffc598, [(205,187),(259,185),(316,189),(235,189)])
        shape(0xb07680, [(0,191),(50,188),(93,212),(136,208),(167,196),(190,200),(215,213),(227,214),(241,209),(296,219),(322,204),(400,193),(400,242),(0,242)])
        shape(0x805d7e, [(0,178),(51,183),(85,195),(120,213),(153,218),(182,226),(205,228),(237,241),(0,241)])
        shape(0x785975, [(400,177),(356,193),(330,202),(323,200),(296,211),(284,221),(267,226),(238,228),(201,240),(400,240)])
        shape(0x604f72, [(0,172),(15,175),(42,187),(57,197),(127,226),(152,228),(192,242),(0,242)])
        shape(0x604f72, [(400,195),(377,199),(358,209),(341,214),(327,224),(293,230),(229,243),(400,248)])
        band([0xffcb88,0xa66b84,0x53416c,0x222946], from: 238)
        for i in 1...160 {
            let y = noise(i+200)*72
            let x = i % 3 == 0 ? 286 + (noise(i)-0.5)*(y+24) : 400*noise(i)
            let rect = CGRect(x: x, y: 238+y, width: 2+noise(i+400)*15, height: 0.3+noise(i+600))
            c.fill(Path(rect), with: .color(ink(0xffedbb).opacity(abs(x-286) < 20 ? 0.65 : 0.22)))
        }
        shape(0x34395e, [(0,200),(20,202),(67,226),(115,236),(164,246),(192,247),(211,252),(0,256)])
        shape(0x34395e, [(400,211),(381,214),(358,228),(325,232),(310,242),(263,247),(400,249)])
        pines(0x34395e,(0,206),(110,238),17,84)
        pines(0x34395e,(400,213),(321,237),16,64)
        shape(0x222946, [(400,228),(364,246),(324,258),(298,259),(262,268),(400,272)])
        shape(0x222946, [(0,232),(40,247),(83,258),(113,262),(135,274),(179,278),(0,288)])
        pines(0x222946,(0,236),(127,271),26,102)
        pines(0x222946,(401,234),(326,260),28,64)
        shape(0x222946, [(310,260),(313,232),(318,232),(320,260)])
        shape(0x222946, [(309,235),(309,229),(315,225),(321,229),(321,235)])
        shape(0xffdf91, [(312,230),(318,230),(318,233),(312,233)])
        light(315,231,11,ink(0xffdf91).opacity(0.85))
        shape(0xfff1d5, [(209,247),(209,267),(200,267)])
        shape(0xfff1d5, [(211,251),(217,266),(211,266)])
        shape(0x222946, [(197,268),(219,268),(215,271),(201,271)])
        shape(0xffce9f, [(202,273),(217,274),(204,275)])
        shape(0x141d33, [(0,260),(51,273),(93,289),(124,307),(158,311),(203,333),(290,297),(350,279),(400,242),(400,345),(0,345)])
        pines(0x141d33,(0,268),(121,306),79,44)
        pines(0x141d33,(401,258),(302,301),90,48)
        for (x,y): Point in [(110,174),(131,183),(89,163)] {
            shape(0x604f72, [(x,y),(x+5,y),(x+8,y+2),(x+10,y-2),(x+16,y-4),(x+11,y),(x+8,y+5),(x+5,y+2)])
        }
    }

    func mesa() {
        band([0x371f49,0x884462,0xe8795f,0xffb15b,0xffdf88], to: 242)
        stars(42, height: 126)
        light(138,208,91,ink(0xffdc72))
        dot(138,208,24,ink(0xfff4c9))
        shape(0xffb471, [(184,179),(247,175),(328,179),(245,181)])
        shape(0xe58450, [(0,242),(155,218),(195,216),(202,195),(221,195),(226,213),(301,220),(400,216),(400,345),(0,345)])
        shape(0xb45246, [(0,187),(11,193),(20,215),(57,226),(131,234),(194,237),(228,223),(248,219),(257,202),(262,171),(301,170),(304,192),(311,197),(314,209),(321,193),(325,182),(331,183),(337,204),(367,211),(400,215),(400,345),(0,345)])
        shape(0x8b4149, [(273,174),(301,170),(304,192),(311,197),(314,209),(321,193),(325,182),(331,183),(337,204),(367,211),(400,215),(400,245),(210,238),(261,225),(275,204)])
        shape(0x743146, [(0,170),(25,174),(30,194),(36,201),(37,210),(48,217),(54,188),(68,189),(71,214),(83,224),(106,235),(153,246),(220,255),(400,252),(400,345),(0,345)])
        shape(0x55253d, [(0,253),(115,259),(217,262),(280,250),(352,228),(365,213),(380,211),(400,199),(400,345),(0,345)])
        shape(0xffb979, [(156,242),(240,246),(167,255),(232,260),(280,268),(201,285),(174,301),(90,312),(164,283),(250,268),(148,255),(222,246)])
        shape(0x281c35, [(0,241),(53,257),(95,273),(137,298),(175,314),(243,306),(289,285),(331,270),(400,247),(400,345),(0,345)])
        for (x,y): Point in [(54,266),(349,274),(375,262)] {
            let h: CGFloat = x == 349 ? 35 : 55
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
        band([0x080f2a,0x132547,0x254e74,0x74b7be], to: 255)
        stars(173, height: 208)
        light(313,169,53,ink(0xa9fbf5).opacity(0.3))
        dot(313,169,13,ink(0xe6fff8))
        dot(308,164,12,ink(0x285677))
        for x: CGFloat in stride(from: -1, through: 402, by: 1) {
            let y = 117 + sin(x/68)*41 + sin(x/31)*18
            let end = CGPoint(x: x, y: y)
            let start = CGPoint(x: x+28, y: y-113-noise(Int(x))*20)
            var ray = Path()
            ray.move(to: start)
            ray.addLine(to: end)
            let color = ink(0x51ffcd).opacity(0.33 + noise(Int(x))*0.25)
            let grad = Gradient(stops: [.init(color: .clear, location: 0),
                                        .init(color: ink(0x9798ff).opacity(0.15), location: 0.45),
                                        .init(color: color, location: 0.93),
                                        .init(color: .clear, location: 1)])
            c.stroke(ray, with: .linearGradient(grad, startPoint: start, endPoint: end), lineWidth: 1.15)
        }
        shape(0x467696, [(0,227),(59,186),(108,216),(151,172),(184,208),(215,196),(247,218),(280,204),(350,224),(400,192),(400,260),(0,260)])
        shape(0xb6ecec, [(112,212),(151,172),(184,208),(158,188),(156,197),(148,184),(133,204),(134,195)])
        shape(0x274666, [(0,164),(51,201),(89,216),(134,227),(181,213),(206,225),(275,199),(299,223),(350,206),(400,181),(400,259),(0,259)])
        band([0x9ad0db,0x5d83ae,0x142649], from: 245)
        pines(0x203c54,(0,246),(400,247),44,320)
        shape(0xb1d8e2, [(0,239),(89,252),(177,244),(272,249),(400,233),(400,265),(317,264),(188,257),(42,269),(0,262)])
        shape(0x162742, [(228,255),(228,236),(244,224),(274,224),(287,236),(287,255)])
        shape(0xe2f6fa, [(220,239),(243,219),(276,219),(292,237),(259,237),(244,225),(227,239)])
        shape(0xffd17b, [(237,240),(246,240),(246,249),(237,249)])
        shape(0xffd17b, [(266,241),(277,241),(277,247),(266,247)])
        light(242,245,24,ink(0xffbb64).opacity(0.75))
        shape(0x101f38, [(0,248),(115,280),(216,308),(310,279),(400,248),(400,345),(0,345)])
        pines(0x101f38,(0,253),(124,285),94,41)
        pines(0x101f38,(400,255),(304,285),96,32)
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
        band([0x082d37,0x175155,0x52877b,0xc9daa8,0x799980], to: 322)
        light(227,206,102,ink(0xffedb7).opacity(0.8))
        dot(227,206,20,ink(0xfff3c9))
        ribbon(0x739679, [(0,207),(35,169),(108,218),(195,266),(296,216),(360,170),(400,184),
                          (409,238),(400,265),(205,290),(0,269)])
        ribbon(0x508071, [(0,221),(55,199),(145,252),(198,264),(277,245),(367,198),(400,227),
                          (430,278),(385,307),(204,306),(0,299)])
        ribbon(0xbdd4af, [(10,259),(86,250),(201,261),(263,270),(361,244),(337,275),(49,287)])
        ribbon(0x346b5d, [(0,220),(69,241),(129,271),(194,293),(265,264),(317,243),(400,226),
                          (423,293),(400,345),(160,357),(0,345)])
        ribbon(0x194d47, [(0,241),(147,304),(257,287),(355,268),(400,233),(421,297),(400,345),(200,365),(0,345)])
        ribbon(0x9cb697, [(144,321),(160,295),(224,286),(273,278),(203,265),(306,276),(243,291),(178,309),(201,345)])
        for i in 1...27 {
            let right = i % 2 == 0
            let x = right ? 400 - noise(i)*71 : noise(i)*71
            let slope: CGFloat = (right ? -1 : 1) * (10 + noise(i+88)*41)
            let y = 242 + min(x,400-x)*0.46
            let w = 1 + 2*noise(i+30)
            let green = i < 16 ? 0x3d7365 : 0x245648
            shape(green, [(x-w,y),(x+slope-w/2,0),(x+slope+w/2,0),(x+w,y)])
        }
        let jade = 0x0d3835
        for (x,dx): Point in [(13,24),(48,-21),(78,-37),(351,39),(386,-19)] {
            let w: CGFloat = x == 99 || x == 344 ? 3.5 : 6
            shape(jade, [(x-w,345),(x+dx-w*0.65,0),(x+dx+w*0.65,0),(x+w,345)])
            for j in 1...6 {
                let y = CGFloat(j)*47 + x.truncatingRemainder(dividingBy: 21)
                if y > 104 && y < 193 { continue }
                let center = x+dx*(1-y/345)
                shape(0x538571, [(center-w-1,y),(center+w+1,y-1),(center+w,y+1),(center-w,y+2)])
                let d: CGFloat = x < 200 ? 1 : -1
                let end = center + d*(18+noise(j+Int(x))*34)
                ribbon(jade, [(center,y),(end,y-33),(end+d*18,y-22),(end,y-29),(center,y+3)])
                for k in 0..<5 {
                    let length = (12+20*noise(j*12+k))*d
                    let lift = CGFloat(k-2)*10
                    ribbon(jade, [(end,y-23),(end+length*0.6,y-31+lift*0.4),(end+length,y-20+lift),
                                  (end+length*0.42,y-21+lift*0.4),(end,y-23)])
                }
            }
        }
        ribbon(0x0d3835, [(0,251),(95,278),(161,335),(294,337),(400,248),(420,320),(400,345),(200,355),(0,345)])
        for i in 1...29 {
            let x = 400*noise(i+31), y = 211+noise(i+400)*108
            light(x,y,5,ink(0xffd770).opacity(0.48))
            dot(x,y,0.9,ink(0xffedab))
        }
    }

    func skyline() {
        band([0x080e28,0x201c50,0x585895,0xe39799], to: 251)
        stars(119, height: 197)
        light(107,188,74,ink(0xffcfa3).opacity(0.4))
        dot(107,188,23,ink(0xffedd3))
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
                               with: .color(ink(lit).opacity(0.25+0.28*Double(layer))))
                    }
                }
            }
        }
        band([0x655c91,0x2f3665,0x0c1431], from: CGFloat(river))
        for i in 0..<137 {
            let x = CGFloat(Int(noise(i)*13)*31)+noise(i+150)*17
            let y = 270+noise(i+264)*48
            let line = CGRect(x: x,y: y,width: noise(i+17)*12+1,height: 1)
            c.fill(Path(line), with: .color(ink(i%3 == 0 ? 0xffc27f : 0x9ea9f7).opacity(0.56)))
        }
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
        shape(0x090e24, [(0,268),(109,309),(260,341),(400,285),(400,345),(0,345)])
    }

    func coast() {
        band([0x092c4b,0x125375,0x2585a0,0xffd991], to: 228)
        light(271,202,77,ink(0xffe79d).opacity(0.68))
        dot(271,202,18,ink(0xfff1cc))
        shape(0xc5e6d7, [(105,177),(166,173),(198,175),(220,177)])
        shape(0xffdfab, [(231,198),(292,197),(349,199),(305,201)])
        shape(0x588d88, [(0,194),(45,176),(67,183),(78,176),(124,210),(192,222),(209,232),(0,232)])
        shape(0x296874, [(400,167),(386,183),(372,181),(359,197),(345,203),(338,220),(295,227),(400,235)])
        band([0x1a7582,0x39beb8,0xa5e6d0,0x318fa4], from: 228)
        for i in 1...93 {
            let d = noise(i)*63
            let x = i%2 == 0 ? 400*noise(i+280) : 270+(noise(i+200)-0.5)*(d+22)
            let line = CGRect(x:x, y:228+d, width:noise(i+80)*16, height:1.3)
            c.fill(Path(line), with: .color(ink(0xfff6c8).opacity(abs(x-270) < 28 ? 0.85 : 0.39)))
        }
        ribbon(0xe9f6df, [(0,249),(68,248),(117,271),(178,298),(314,285),(379,278),(400,282),
                          (328,349),(100,344),(8,332),(0,249)])
        ribbon(0xf1c384, [(0,252),(60,250),(108,272),(163,302),(288,291),(364,280),(400,286),
                          (390,352),(213,355),(70,355),(0,340)])
        ribbon(0xc58b62, [(0,264),(97,271),(158,315),(277,341),(400,294),(411,354),(201,356),(22,361),(0,335)])
        let palm = 0x0b3843
        for (x,y): Point in [(74,203),(21,227),(354,202)] {
            let d: CGFloat = x > 200 ? -1 : 1
            let base = x-59*d
            ribbon(palm, [(base,338),(x-32*d,200),(x,y),(x-22*d,200),(base+19*d,338)])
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
        shape(0x072e36, [(0,245),(23,266),(69,275),(99,309),(198,332),(311,319),(364,278),(400,266),(400,345),(0,345)])
    }

    func hills() {
        band([0x263754,0x485775,0xbb7c74,0xffd387], to: 223)
        stars(39, height: 111)
        light(125,203,91,ink(0xffc45e).opacity(0.85))
        dot(125,203,23,ink(0xffefbf))
        shape(0xfeb38b, [(170,183),(227,178),(298,183),(217,184)])
        ribbon(0xaf7050, [(0,200),(84,189),(148,218),(211,236),(254,207),(337,176),(400,208),
                          (439,305),(230,345),(4,347),(0,311)])
        ribbon(0x966041, [(0,209),(72,192),(185,231),(244,258),(345,208),(388,199),(400,202),
                          (429,344),(188,345),(22,345),(0,331)])
        ribbon(0xd9a550, [(0,245),(91,207),(200,248),(306,280),(400,235),(420,346),(220,345),(12,353),(0,337)])
        ribbon(0x9a8338, [(0,286),(89,290),(190,247),(333,193),(400,233),(420,356),(251,345),(10,347),(0,345)])
        ribbon(0x5f6434, [(0,226),(98,215),(208,278),(291,330),(400,255),(429,345),(214,345),(45,349),(0,337)])
        let olive = 0x313f2d
        for (x,y): Point in [(182,252),(205,242),(222,237),(236,232),(251,229),(311,222),(325,221),(345,224),(365,225),(384,230),(39,232),(68,230),(97,236)] {
            let top = y-18-25*noise(Int(x))
            ribbon(olive, [(x,y),(x-8, y-7),(x,top),(x+8,y-7),(x,y)])
        }
        shape(0xf6cf86, [(260,226),(260,207),(277,197),(302,206),(302,223)])
        shape(0xa96839, [(281,223),(281,207),(302,207),(302,223)])
        shape(0x793b2f, [(256,208),(270,195),(292,195),(306,208),(280,208),(270,199)])
        shape(0x522f28, [(267,225),(267,215),(273,215),(273,225)])
        for x in [285,295] { c.fill(Path(CGRect(x:x,y:211,width:3,height:5)), with: .color(ink(0x57342b))) }
        ribbon(0xf2c478, [(271,224),(200,239),(272,247),(370,256),(206,297),(364,248),(261,249),(192,240),(271,224)])
        ribbon(0x303f2f, [(0,274),(61,243),(209,289),(312,319),(400,254),(426,347),(229,345),(30,350),(0,340)])
        ribbon(0x182e29, [(0,284),(92,267),(175,305),(251,334),(400,273),(430,350),(180,345),(22,351),(0,345)])
        for (x,h): Point in [(20,112),(47,86),(69,122),(365,91),(385,75)] {
            ribbon(0x182e29, [(x,296),(x-17,280),(x,296-h),(x+17,280),(x,296)])
        }
    }
}

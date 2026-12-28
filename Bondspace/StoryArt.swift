import Foundation

/// The comic is drawn from plain paths, so it stays sharp at any size.
struct Mark {
    let d: String
    var fill: UInt32?
    var line: UInt32?
    var width = 0.0
    var alpha = 1.0
}
enum Pen {
    enum Step { case move(Double,Double), line(Double,Double), curve(Double,Double,Double,Double,Double,Double), close }
    /// Reads M, L, C and Z with absolute coordinates.
    static func steps(_ d: String) -> [Step] {
        var out = [Step](), key: Substring = "", n = [Double]()
        for word in d.split(separator:" ") {
            if let x = Double(word) {
                n.append(x)
                switch (key,n.count) {
                case ("M",2): out.append(.move(n[0],n[1])); n = []; key = "L"
                case ("L",2): out.append(.line(n[0],n[1])); n = []
                case ("C",6): out.append(.curve(n[0],n[1],n[2],n[3],n[4],n[5])); n = []
                case ("M",1),("L",1),("C",1...5): break
                default: return []
                }
            } else if word == "Z" { out.append(.close) }
            else if ["M","L","C"].contains(word), n.isEmpty { key = word }
            else { return [] }
        }
        return n.isEmpty ? out : []
    }
}

struct Art {
    static let size = (w:360.0,h:380.0)
    var marks = [Mark]()
    private var ox = 0.0, oy = 0.0, k = 1.0, flip = 1.0

    private static let ink: UInt32 = 0x101F3B, skin: UInt32 = 0x9C5F3A, hair: UInt32 = 0x231A1E, hoodie: UInt32 = 0xF7B92F
    private static let blue: UInt32 = 0x1F52EB, white: UInt32 = 0xFFFFFF, red: UInt32 = 0xF23A32, wood: UInt32 = 0xC98B52

    // MARK: Tools
    private mutating func at(_ x: Double, _ y: Double, _ scale: Double = 1, flip mirrored: Bool = false, _ draw: (inout Art) -> Void) {
        let old = (ox,oy,k,flip)
        (ox,oy,k,flip) = (ox+x*k*flip,oy+y*k,k*scale,mirrored ? -flip : flip)
        draw(&self)
        (ox,oy,k,flip) = old
    }
    private mutating func path(_ d: String, _ fill: UInt32? = nil, _ line: UInt32? = nil, _ width: Double = 4, _ alpha: Double = 1) {
        var isX = true
        let moved = d.split(separator:" ").map { word -> String in
            guard let v = Double(word) else { return String(word) }
            defer { isX.toggle() }
            return String(format:"%.1f",isX ? ox+v*k*flip : oy+v*k)
        }
        marks.append(Mark(d:moved.joined(separator:" "),fill:fill,line:line,width:line == nil ? 0 : width*k,alpha:alpha))
    }
    private mutating func oval(_ x: Double, _ y: Double, _ rx: Double, _ ry: Double, _ fill: UInt32?, _ line: UInt32? = nil, _ width: Double = 4, _ alpha: Double = 1) {
        let c = 0.5523
        path("M \(x-rx) \(y) C \(x-rx) \(y-ry*c) \(x-rx*c) \(y-ry) \(x) \(y-ry) C \(x+rx*c) \(y-ry) \(x+rx) \(y-ry*c) \(x+rx) \(y) C \(x+rx) \(y+ry*c) \(x+rx*c) \(y+ry) \(x) \(y+ry) C \(x-rx*c) \(y+ry) \(x-rx) \(y+ry*c) \(x-rx) \(y) Z",fill,line,width,alpha)
    }
    private mutating func box(_ x: Double, _ y: Double, _ w: Double, _ h: Double, _ r: Double, _ fill: UInt32?, _ line: UInt32? = nil, _ width: Double = 4, _ alpha: Double = 1) {
        let c = r*0.4477, a = x+w, b = y+h
        path("M \(x+r) \(y) L \(a-r) \(y) C \(a-c) \(y) \(a) \(y+c) \(a) \(y+r) L \(a) \(b-r) C \(a) \(b-c) \(a-c) \(b) \(a-r) \(b) L \(x+r) \(b) C \(x+c) \(b) \(x) \(b-c) \(x) \(b-r) L \(x) \(y+r) C \(x) \(y+c) \(x+c) \(y) \(x+r) \(y) Z",fill,line,width,alpha)
    }
    /// A thick rounded limb with an outline.
    private mutating func limb(_ d: String, _ color: UInt32, _ width: Double = 27) {
        path(d,nil,Self.ink,width+8)
        path(d,nil,color,width)
    }
    private mutating func hand(_ x: Double, _ y: Double, _ color: UInt32 = Art.skin) { oval(x,y,17,16,color,Self.ink) }

    // MARK: Cast
    private enum Mood { case worried, shocked, excited, happy, cold, yuck, hungry, flat }
    private mutating func head(_ mood: Mood, look: (Double,Double) = (0,0)) {
        let ink = Self.ink
        for s in [-1.0,1.0] { oval(57*s,8,11,14,Self.skin,ink) }
        for (x,y,r) in [(-44.0,-34.0,24.0),(-20,-54,27),(10,-58,28),(38,-44,26),(52,-22,17),(-54,-14,15)] { oval(x,y,r,r,Self.hair,ink) }
        path("M -56 -6 C -56 -48 56 -48 56 -6 C 56 42 30 62 0 62 C -30 62 -56 42 -56 -6 Z",Self.skin,ink)
        for (x,y,r) in [(-36.0,-36.0,17.0),(-12,-43,19),(14,-43,19),(38,-34,17)] { oval(x,y,r,r*0.8,Self.hair) }
        if mood == .cold { oval(-36,27,11,7,0x6FB7FF,nil,0,0.75); oval(36,27,11,7,0x6FB7FF,nil,0,0.75) }
        if mood == .happy || mood == .excited { oval(-37,26,10,6,0xE0733F,nil,0,0.7); oval(37,26,10,6,0xE0733F,nil,0,0.7) }
        for s in [-1.0,1.0] {
            let x = 22*s
            switch mood {
            case .happy: path("M \(x-12) 6 C \(x-8) -8 \(x+8) -8 \(x+12) 6",nil,ink,6)
            case .flat,.hungry:
                oval(x,4,14,14,Self.white,ink)
                oval(x+look.0,7+look.1,5.5,5.5,ink)
                path("M \(x-15) 2 L \(x-15) -13 L \(x+15) -13 L \(x+15) 2 Z",Self.skin)
                path("M \(x-15) 1 L \(x+15) 1",nil,ink,5)
            default:
                let r = mood == .shocked || mood == .excited ? 17.0 : 14
                oval(x,2,r,r+2,Self.white,ink)
                oval(x+look.0,4+look.1,mood == .shocked ? 5 : 7,mood == .shocked ? 5 : 7,ink)
                oval(x+look.0+2,2+look.1,2,2,Self.white)
            }
            // Brows slope with the feeling.
            let y = mood == .shocked || mood == .excited ? -26.0 : -20, inner = mood == .worried || mood == .cold || mood == .hungry ? -5.0 : mood == .yuck ? 6 : 0
            path("M \(x-12*s) \(y+inner) L \(x+13*s) \(y)",nil,ink,6)
        }
        switch mood {
        case .happy: path("M -20 28 C -12 52 12 52 20 28 Z",Self.white,ink)
        case .excited: path("M -22 26 C -16 58 16 58 22 26 Z",0x7A1F2B,ink); oval(0,44,10,5,0xF07A7A)
        case .shocked: oval(0,38,10,13,0x7A1F2B,ink)
        case .worried: path("M -16 40 C -8 30 8 30 16 40",nil,ink,5)
        case .hungry: path("M -14 38 C -6 32 6 32 14 38",nil,ink,5)
        case .flat: path("M -14 36 L 14 36",nil,ink,5)
        case .yuck: path("M -20 36 C -12 26 -6 46 2 36 C 8 28 14 44 20 34",nil,ink,5)
        case .cold:
            box(-19,28,38,16,6,Self.white,ink)
            for x in [-9.5,0,9.5] { path("M \(x) 28 L \(x) 44",nil,ink,3) }
        }
    }
    private mutating func kid(_ mood: Mood, look: (Double,Double) = (0,0), left: String, right: String, hands: Bool = true) {
        let ink = Self.ink
        path("M -70 330 C -76 118 -56 66 0 66 C 56 66 76 118 70 330 Z",Self.hoodie,ink)
        path("M -34 78 C -20 100 20 100 34 78",nil,ink,4)
        path("M -10 90 L -12 118 M 10 90 L 12 118",nil,Self.white,5)
        head(mood,look:look)
        for d in [left,right] where !d.isEmpty {
            limb(d,Self.hoodie)
            let n = d.split(separator:" ").compactMap { Double($0) }
            if hands { hand(n[n.count-2],n[n.count-1]) }
        }
    }
    private mutating func janitor() {
        let ink = Self.ink, tan: UInt32 = 0xE8B48C
        path("M -74 330 C -82 118 -60 66 0 66 C 60 66 82 118 74 330 Z",0x4C8C6B,ink)
        path("M -30 72 L -36 330 M 30 72 L 36 330",nil,0x2F6249,12)
        for s in [-1.0,1.0] { oval(56*s,8,11,14,tan,ink) }
        path("M -56 -6 C -56 -48 56 -48 56 -6 C 56 42 30 62 0 62 C -30 62 -56 42 -56 -6 Z",tan,ink)
        path("M -60 -18 C -60 -72 60 -72 60 -18 Z",0x2F6249,ink)
        path("M -64 -18 L 78 -18 C 84 -6 66 -6 58 -6 L -58 -8 Z",0x4C8C6B,ink)
        for x in [-22.0,22] {
            oval(x,10,11,11,Self.white,ink)
            oval(x-3,12,4.5,4.5,ink)
            path("M \(x-12) 7 L \(x+12) 7",nil,ink,5)
        }
        path("M -30 42 C -26 24 -6 24 0 32 C 6 24 26 24 30 42 C 16 38 8 42 0 38 C -8 42 -16 38 -30 42 Z",0xB9BEC8,ink)
    }

    // MARK: Things
    private mutating func molecule(_ atoms: [(String,Double,Double)], _ bonds: [(Int,Int,Int)], glow: Bool = true) {
        if glow { oval(0,0,74,60,0xFFF3B8,nil,0,0.85) }
        for (a,b,n) in bonds {
            let p = atoms[a], q = atoms[b], dx = q.1-p.1, dy = q.2-p.2, l = max(1,(dx*dx+dy*dy).squareRoot())
            for i in 0..<n {
                let o = (Double(i)-Double(n-1)/2)*7
                path("M \(p.1-dy/l*o) \(p.2+dx/l*o) L \(q.1-dy/l*o) \(q.2+dx/l*o)",nil,0x8A93A6,n == 1 ? 6 : 4.5)
            }
        }
        for (e,x,y) in atoms {
            let r = e == "H" ? 8.0 : e == "C" ? 13 : 12.5
            oval(x,y,r,r,["H":Self.white,"C":0x22304F,"O":Self.red][e] ?? Self.blue,Self.ink,3)
            oval(x-r*0.32,y-r*0.36,r*0.25,r*0.22,Self.white,nil,0,0.85)
        }
    }
    private mutating func room(_ wall: UInt32, _ floor: UInt32) {
        box(0,0,360,380,0,wall)
        box(0,300,360,80,0,floor)
        path("M 0 300 L 360 300",nil,Self.ink,4)
    }
    private mutating func shelf(_ x: Double, _ y: Double, _ w: Double) {
        for (i,c) in [Self.red,0x37B58A,Self.blue,0xF7B92F,0xB9BEC8].enumerated() where 14+Double(i)*30 < w-22 {
            let px = x+12+Double(i)*30, h = [34.0,26,40,30,36][i]
            box(px,y-h,20,h,4,c as UInt32,Self.ink,3)
            box(px+5,y-h-8,10,9,2,Self.white,Self.ink,3)
        }
        box(x,y,w,11,3,Self.wood,Self.ink)
    }
    private mutating func doorway(_ x: Double, _ y: Double, open: Bool = false) {
        box(x-9,y-9,142,268,4,0x7C5530,Self.ink)
        box(x,y,124,259,2,open ? 0xFFF1C4 : 0xB7763F,Self.ink)
        guard !open else { return }
        box(x+16,y+116,92,60,4,0xA36634,Self.ink,3)
        box(x+16,y+190,92,56,4,0xA36634,Self.ink,3)
        oval(x+108,y+150,8,8,0xF7D36B,Self.ink)
    }
    /// P U L L, the joke hiding in the first picture.
    private mutating func pullSign(_ x: Double, _ y: Double) {
        box(x,y,86,36,5,Self.white,Self.ink)
        let pen = Self.red
        path("M \(x+12) \(y+28) L \(x+12) \(y+8) L \(x+19) \(y+8) C \(x+29) \(y+8) \(x+29) \(y+19) \(x+19) \(y+19) L \(x+12) \(y+19)",nil,pen,4.5)
        path("M \(x+34) \(y+8) L \(x+34) \(y+20) C \(x+34) \(y+31) \(x+48) \(y+31) \(x+48) \(y+20) L \(x+48) \(y+8)",nil,pen,4.5)
        for dx in [56.0,70] { path("M \(x+dx) \(y+8) L \(x+dx) \(y+28) L \(x+dx+9) \(y+28)",nil,pen,4.5) }
    }
    private mutating func desk(_ y: Double) {
        box(24,y+20,18,380-y,2,0x9A6535,Self.ink)
        box(318,y+20,18,380-y,2,0x9A6535,Self.ink)
        box(8,y,344,24,6,Self.wood,Self.ink)
    }
    private mutating func bottle(_ color: UInt32) {
        path("M -24 -6 C -24 -22 -10 -22 -10 -36 L 10 -36 C 10 -22 24 -22 24 -6 L 24 54 C 24 60 20 64 14 64 L -14 64 C -20 64 -24 60 -24 54 Z",color,Self.ink)
        box(-13,-52,26,17,4,Self.white,Self.ink)
        box(-24,6,48,34,0,Self.white,Self.ink,3)
        path("M 0 11 C 5 19 9 23 9 28 C 9 38 -9 38 -9 28 C -9 23 -5 19 0 11 Z",color)
    }
    private mutating func banana(_ color: UInt32) {
        path("M -58 -14 C -44 34 30 48 62 -2 L 54 -16 C 26 14 -24 10 -44 -22 Z",color,Self.ink)
        path("M -52 -16 C -34 20 26 26 57 -6",nil,Self.ink,2.5,0.45)
        box(-61,-32,15,16,3,0x5B4630,Self.ink,3)
    }
    private mutating func lines(_ x: Double, _ y: Double, _ r: Double, _ n: Int, _ color: UInt32, from start: Double = 0, sweep: Double = 360, length: Double = 16) {
        for i in 0..<n {
            let a = (start+sweep*Double(i)/Double(sweep == 360 ? n : max(1,n-1)))*Double.pi/180
            path("M \(x+cos(a)*r) \(y+sin(a)*r) L \(x+cos(a)*(r+length)) \(y+sin(a)*(r+length))",nil,color,5)
        }
    }

    // MARK: Pictures
    private static func make(_ draw: (inout Art) -> Void) -> Art { var a = Art(); draw(&a); return a }

    static let door = make { a in
        a.room(0xBFD3FA,0x8FA6D6)
        a.doorway(196,42)
        a.pullSign(214,86)
        a.shelf(14,112,140)
        a.shelf(14,190,110)
        a.at(196,158) { $0.kid(.worried,look:(5,-1),left:"M -54 118 C -84 150 -74 186 -50 196",right:"M 52 116 C 84 108 96 84 92 56") }
        a.lines(300,204,14,3,ink,from:-40,sweep:80,length:12)
    }
    static let glued = make { a in
        a.room(0xFFD9A8,0xE0A66C)
        a.shelf(16,96,160)
        a.at(188,128) { $0.kid(.shocked,look:(-7,6),left:"M -50 118 C -92 128 -112 142 -118 158",right:"M 52 116 C 98 94 104 40 84 12",hands:true) }
        a.desk(300)
        a.path("M 34 300 C 36 284 54 288 60 280 C 72 270 88 286 98 284 C 108 290 112 294 112 300 Z",0xF4FBFF,ink)
        a.oval(70,286,20,14,skin,ink)
        a.at(290,238) { $0.path("M -14 62 L -14 14 L -5 -8 L 5 -8 L 14 14 L 14 62 Z",white,ink); $0.path("M -4 -8 L 0 -24 L 4 -8 Z",red,ink); $0.box(-14,26,28,20,0,red,ink,3) }
        a.lines(70,280,30,5,red,from:-150,sweep:120)
    }
    static let power = make { a in
        a.room(0x1C2D66,0x14204A)
        for (x,y,r) in [(30.0,40.0,3.0),(330,60,4),(70,120,3),(318,190,3),(24,230,4),(180,24,3)] { a.oval(x,y,r,r,0xFFF3B8) }
        a.at(118,150) { $0.kid(.excited,look:(7,-2),left:"",right:"M 50 118 C 86 128 104 118 116 96") }
        a.desk(300)
        a.oval(66,292,22,14,skin,ink)
        a.at(238,186) { $0.bottle(0x6FD0F2) }
        // Isopropyl alcohol, with the two spare hydrogens lit up.
        a.at(262,78,1.05) { b in
            for (x,y) in [(0.0,-44.0),(40,28)] { b.oval(x,y,15,15,0xF7B92F,nil,0,0.95) }
            b.molecule([("C",-44,14),("C",0,-12),("C",44,-14),("O",12,26),("H",0,-44),("H",40,28),("H",-68,0),("H",-58,38),("H",-30,42),("H",48,-42),("H",70,-24),("H",68,4)],
                       [(0,1,1),(1,2,1),(1,3,1),(1,4,1),(3,5,1),(0,6,1),(0,7,1),(0,8,1),(2,9,1),(2,10,1),(2,11,1)],glow:false)
            for (x,y) in [(0.0,-44.0),(40,28)] { b.oval(x,y,15,15,nil,0xF7B92F,4) }
        }
    }
    static let cold = make { a in
        a.room(0xA9D8FF,0x7DB4EA)
        for x in stride(from:10.0,to:360,by:34) {
            let h = 16+Double(Int(x*7)%26)
            a.path("M \(x) 0 L \(x+22) 0 L \(x+11) \(h+14) Z",white,0x5FA2E0,3)
        }
        a.at(176,158) { $0.kid(.cold,left:"M -52 120 C -76 168 -30 176 6 156",right:"M 52 120 C 78 164 40 188 -2 172") }
        for (x,y) in [(48.0,120.0),(300,96),(306,220),(56,232),(326,276),(22,176)] {
            for t in [0.0,60,120] {
                let c = cos(t*Double.pi/180)*12, s = sin(t*Double.pi/180)*12
                a.path("M \(x-c) \(y-s) L \(x+c) \(y+s)",nil,white,4)
            }
        }
        for s in [-1.0,1.0] { for i in 0..<3 { let y = 190+Double(i)*34; a.path("M \(176+s*92) \(y) C \(176+s*98) \(y+8) \(176+s*86) \(y+14) \(176+s*94) \(y+22)",nil,ink,4) } }
    }
    static let dirty = make { a in
        a.room(0xDCE7C4,0xA9B98A)
        a.shelf(200,92,150)
        a.at(140,140) { b in
            b.kid(.yuck,look:(6,6),left:"M -52 118 C -92 136 -98 104 -84 72",right:"M 52 118 C 84 142 100 116 92 84")
            for (x,y) in [(-84.0,72.0),(92,84)] {
                for (dx,dy,r) in [(-7.0,-5.0,6.0),(7,3,7),(-2,9,5),(9,-9,4)] { b.oval(x+dx,y+dy,r,r*0.85,0x5C7A2E) }
                b.lines(x,y-8,22,3,0x5C7A2E,from:-130,sweep:80,length:12)
            }
        }
        a.desk(312)
        a.at(306,238) { b in
            b.box(-24,-20,48,96,8,0xDDE6F5,ink)
            b.box(-24,12,48,34,0,blue,ink,3)
            b.path("M -20 -20 C -20 -36 20 -36 20 -20 Z",0xB9BEC8,ink)
            b.box(-9,-50,18,18,4,white,ink)
            for t in [0.0,60,120] { let c = cos(t*Double.pi/180)*11, s = sin(t*Double.pi/180)*11; b.path("M \(-c) \(29-s) L \(c) \(29+s)",nil,white,4) }
        }
    }
    static let clean = make { a in
        a.room(0xFFD08A,0xF2A65A)
        a.oval(180,170,170,170,0xFFE7B8,nil,0,0.8)
        a.at(180,160) { b in
            b.kid(.happy,left:"M -52 118 C -96 104 -110 60 -96 22",right:"M 52 118 C 96 104 110 60 96 22")
            for x in [-96.0,96] { b.lines(x,22,26,7,white,from:-170,sweep:160,length:13) }
        }
        a.at(180,40,0.72) { $0.molecule([("C",-34,8),("C",6,-10),("O",42,12),("H",64,-6),("H",-54,-12),("H",-46,32),("H",-24,-26),("H",0,-38),("H",16,18)],
                                        [(0,1,1),(1,2,1),(2,3,1),(0,4,1),(0,5,1),(0,6,1),(1,7,1),(1,8,1)],glow:false) }
    }
    static let hungry = make { a in
        a.room(0xE7DBFB,0xB9A5E3)
        a.at(128,142) { $0.kid(.hungry,look:(6,4),left:"M -54 120 C -66 176 -30 196 -4 186",right:"M 52 116 C 84 118 100 108 112 98") }
        a.path("M 92 276 C 100 268 108 286 118 276 C 128 266 134 284 142 276",nil,ink,5)
        a.at(270,214) { $0.banana(0x6DB24A) }
        a.path("M 306 176 L 320 164 M 316 192 L 334 188 M 292 170 L 296 152",nil,ink,5)
        a.at(280,70) { b in
            b.oval(0,0,66,50,white,ink)
            b.oval(-50,54,9,8,white,ink)
            b.oval(-66,76,5,5,white,ink)
            b.at(0,2,0.8) { $0.banana(0xFFD93B) }
        }
    }
    static let ripen = make { a in
        a.room(0xC8F0DC,0x8ACDAE)
        a.at(112,146) { b in
            b.kid(.excited,look:(6,3),left:"M -52 118 C -92 112 -86 72 -58 52",right:"M 52 116 C 84 126 96 122 108 112")
            b.path("M -76 22 L -40 22 L -46 66 L -70 66 Z",0xDDF3FF,ink)
            b.path("M -72 38 L -44 38 L -48 62 L -68 62 Z",0x6FC3FF)
        }
        a.desk(306)
        a.at(270,272) { $0.banana(0x7DBB4B) }
        for (x,y,s) in [(270.0,186.0,0.62),(316,122,0.5),(232,112,0.46)] {
            a.at(x,y,s) { $0.molecule([("C",-18,0),("C",18,0),("H",-38,-24),("H",-38,24),("H",38,-24),("H",38,24)],[(0,1,2),(0,2,1),(0,3,1),(1,4,1),(1,5,1)]) }
        }
    }
    static let waiting = make { a in
        a.room(0xC9CDD8,0x9AA1B3)
        a.oval(288,72,42,42,white,ink)
        a.path("M 288 72 L 312 58 M 288 72 L 303 83",nil,ink,5)
        a.at(120,186) { $0.kid(.flat,look:(6,3),left:"",right:"",hands:false) }
        a.desk(300)
        a.limb("M 66 306 C 74 270 100 262 122 252",hoodie)
        a.hand(128,244)
        a.at(262,264) { $0.banana(0x7DBB4B) }
        for (i,x) in [56.0,36,20].enumerated() { a.oval(x+16,96-Double(i)*24,5,5,ink) }
    }
    static let pull = make { a in
        a.room(0xBFD3FA,0x8FA6D6)
        a.doorway(180,38,open:true)
        a.path("M 304 38 L 352 14 L 352 330 L 304 297 Z",0xB7763F,ink)
        a.at(242,146,0.92) { $0.janitor() }
        a.at(26,30,1.35) { $0.pullSign(0,0) }
        a.at(86,212,0.92) { $0.kid(.flat,look:(6,-5),left:"M -54 120 C -70 150 -64 176 -56 190",right:"M 54 120 C 70 150 64 176 56 190") }
    }

    // MARK: The counter
    enum Feeling { case asking, pleased, annoyed }
    private struct Look { let skin, hair, shirt, trim: UInt32 }
    private static let looks = [Look(skin:0xF1C6A0,hair:0xE0457B,shirt:0x2B2F4A,trim:0x8B5CF6), Look(skin:0xC68642,hair:0x2A1B14,shirt:0x37B58A,trim:0xFFFFFF),
                                Look(skin:0xE8B48C,hair:0xB5562B,shirt:0xC9563C,trim:0x5C7A2E), Look(skin:0x6E4128,hair:0xC9CDD8,shirt:0x7A4FD0,trim:0xF7B92F),
                                Look(skin:0xF3D0B0,hair:0x3B2A20,shirt:0xFFFFFF,trim:0xF23A32)]

    private mutating func face(_ mood: Feeling, _ skin: UInt32, lashes: Bool = false) {
        let ink = Self.ink
        for s in [-1.0,1.0] {
            let x = 21*s
            if mood == .pleased { path("M \(x-11) 7 C \(x-7) -7 \(x+7) -7 \(x+11) 7",nil,ink,6) }
            else {
                oval(x,3,12,13,Self.white,ink)
                oval(x-2*(mood == .annoyed ? 0 : 1),6,6,6,ink)
                if mood == .annoyed { path("M \(x-14) 0 L \(x-14) -14 L \(x+14) -14 L \(x+14) 0 Z",skin); path("M \(x-13) \(-1+4*s) L \(x+13) \(-1-4*s)",nil,ink,5) }
                if lashes { path("M \(x+11*s) -5 L \(x+17*s) -11",nil,ink,4) }
            }
            let inner = mood == .annoyed ? 6.0 : mood == .asking ? -5 : 0
            path("M \(x-11*s) \(-21+inner) L \(x+12*s) -21",nil,ink,5)
        }
        switch mood {
        case .pleased: path("M -20 26 C -14 54 14 54 20 26 Z",0x7A1F2B,ink); oval(0,41,9,4.5,0xF07A7A); oval(-36,24,9,6,0xF07A5A,nil,0,0.6); oval(36,24,9,6,0xF07A5A,nil,0,0.6)
        case .asking: path("M -12 36 C -6 30 6 30 12 36",nil,ink,5)
        case .annoyed: path("M -17 40 C -8 27 8 27 17 40",nil,ink,5)
        }
    }
    private mutating func body(_ look: Look, wide: Double = 0) {
        path("M \(-74-wide) 260 C \(-80-wide) 116 -58 66 0 66 C 58 66 \(80+wide) 116 \(74+wide) 260 Z",look.shirt,Self.ink)
        path("M -17 50 L -17 76 C -10 88 10 88 17 76 L 17 50 Z",look.skin,Self.ink)
    }
    private mutating func skull(_ look: Look) {
        for s in [-1.0,1.0] { oval(54*s,8,10,13,look.skin,Self.ink) }
        path("M -53 -6 C -53 -50 53 -50 53 -6 C 53 42 28 60 0 60 C -28 60 -53 42 -53 -6 Z",look.skin,Self.ink)
    }
    private mutating func arm(_ d: String, _ look: Look) {
        limb(d,look.shirt,25)
        let n = d.split(separator:" ").compactMap { Double($0) }
        oval(n[n.count-2],n[n.count-1],16,15,look.skin,Self.ink)
    }
    private mutating func customer(_ who: Int, _ mood: Feeling) {
        let look = Self.looks[who], ink = Self.ink
        switch who {
        case 0:
            // Bex: pink bob, headphones, one hand up to show the polish.
            path("M -66 -10 C -74 -84 74 -84 66 -10 L 70 58 C 50 72 -50 72 -70 58 Z",look.hair,ink)
            body(look); skull(look); face(mood,look.skin,lashes:true)
            path("M -56 -2 C -58 -70 58 -72 57 -2 C 40 -12 30 -24 24 -36 C 4 -18 -36 -14 -56 -2 Z",look.hair,ink)
            path("M -62 -4 C -70 -92 70 -92 62 -4",nil,look.trim,9)
            for s in [-1.0,1.0] { box(62*s-9,-8,18,34,8,look.trim,ink) }
            arm("M 52 116 C 96 118 112 88 104 52",look)
            for (i,dx) in [-13.0,-4,5,14].enumerated() {
                limb("M \(104+dx*0.9) 46 L \(104+dx*1.3) \(i == 0 || i == 3 ? 28 : 23)",look.skin,7)
                if mood != .pleased { oval(104+dx*1.3,i == 0 || i == 3 ? 26 : 21,4.5,5.5,0x8B2FC9) }
            }
        case 1:
            // Otis: small, striped shirt, propeller cap.
            body(look)
            for y in [118.0,150] { path("M \(-55-y*0.06) \(y) L \(55+y*0.06) \(y)",nil,look.trim,10) }
            skull(look); face(mood,look.skin)
            path("M -55 -12 C -57 -34 -48 -40 -40 -40 L 40 -40 C 48 -40 57 -34 55 -12 C 44 -22 -44 -22 -55 -12 Z",look.hair,ink)
            path("M -56 -26 C -54 -78 54 -78 56 -26 Z",0xF7B92F,ink)
            path("M -20 -28 C -18 -60 -8 -66 0 -66 C 8 -66 18 -60 20 -28 Z",0xF23A32,ink)
            path("M 0 -66 L 0 -82",nil,ink,5)
            path("M 0 -82 C -16 -94 -36 -90 -34 -82 C -30 -76 -14 -78 0 -82 C 16 -94 36 -90 34 -82 C 30 -76 14 -78 0 -82 Z",Self.blue,ink)
        case 2:
            // Marlo: hiker with a beard, a wide hat and pack straps.
            body(look,wide:4)
            for s in [-1.0,1.0] { path("M \(38*s) 78 C \(46*s) 130 \(46*s) 190 \(44*s) 250",nil,ink,22); path("M \(38*s) 78 C \(46*s) 130 \(46*s) 190 \(44*s) 250",nil,look.trim,14) }
            skull(look)
            path("M -54 2 C -54 74 -22 84 0 84 C 22 84 54 74 54 2 C 42 24 30 18 0 20 C -30 18 -42 24 -54 2 Z",look.hair,ink)
            if mood == .pleased { path("M -18 34 C -12 56 12 56 18 34 Z",0x7A1F2B,ink) } else { path("M -13 44 C -6 \(mood == .annoyed ? 34 : 39) 6 \(mood == .annoyed ? 34 : 39) 13 44",nil,ink,5) }
            for s in [-1.0,1.0] {
                let x = 21*s
                if mood == .pleased { path("M \(x-11) 5 C \(x-7) -9 \(x+7) -9 \(x+11) 5",nil,ink,6) } else { oval(x,0,12,12,Self.white,ink); oval(x,3,6,6,ink) }
                path("M \(x-11*s) \(mood == .annoyed ? -13 : -23) L \(x+12*s) -20",nil,ink,6)
            }
            path("M -88 -28 C -60 -44 60 -44 88 -28 C 60 -16 -60 -16 -88 -28 Z",0xC9A26B,ink)
            path("M -46 -33 C -44 -86 -18 -82 0 -76 C 18 -82 44 -86 46 -33 C 20 -40 -20 -40 -46 -33 Z",0xC9A26B,ink)
            path("M -46 -40 C -20 -47 20 -47 46 -40",nil,0x7C5530,8)
        case 3:
            // Mrs. Oduya: silver bun, round glasses, gold earrings.
            oval(0,-66,28,26,look.hair,ink)
            body(look); skull(look)
            path("M -56 0 C -62 -66 62 -66 56 0 C 50 -26 26 -38 0 -38 C -26 -38 -50 -26 -56 0 Z",look.hair,ink)
            face(mood,look.skin,lashes:true)
            for s in [-1.0,1.0] { oval(22*s,3,18,18,nil,look.trim,4.5); oval(55*s,30,6,8,look.trim,ink,3) }
            path("M -4 2 L 4 2",nil,look.trim,4.5)
            for (i,x) in [-30.0,-15,0,15,30].enumerated() { oval(x,[80.0,90,94,90,80][i],7,7,look.trim,ink,3) }
        default:
            // Chef Lark: tall hat, neckerchief, curled moustache.
            body(look,wide:14)
            for y in [130.0,166,202] { for x in [-18.0,18] { oval(x,y,5,5,ink) } }
            skull(look); face(mood == .pleased ? .pleased : mood,look.skin)
            path("M 0 24 C -14 12 -34 18 -40 6 C -44 26 -24 36 0 28 C 24 36 44 26 40 6 C 34 18 14 12 0 24 Z",look.hair,ink)
            path("M -30 70 C -12 84 12 84 30 70 L 34 84 L 8 96 L 20 118 L 0 108 L -20 118 L -8 96 L -34 84 Z",look.trim,ink)
            path("M -48 -30 L -52 -70 C -84 -84 -64 -124 -34 -112 C -24 -138 24 -138 34 -112 C 64 -124 84 -84 52 -70 L 48 -30 C 20 -38 -20 -38 -48 -30 Z",Self.white,ink)
            path("M -50 -50 C -20 -58 20 -58 50 -50",nil,0xB9BEC8,4)
            arm("M -62 118 C -116 116 -122 74 -104 44",look)
            arm("M 62 118 C 116 116 122 74 104 44",look)
        }
    }
    private mutating func shop() {
        box(0,0,360,380,0,0x20386F)
        for x in stride(from:0.0,to:360,by:60) { box(x,0,30,380,0,0x243F7C) }
        // Lamps.
        for x in [70.0,290] {
            path("M \(x) 0 L \(x) 26",nil,Self.ink,4)
            path("M \(x-70) 200 L \(x-22) 48 L \(x+22) 48 L \(x+70) 200 Z",0xFFF1C4,nil,0,0.13)
            path("M \(x-26) 48 C \(x-24) 18 \(x+24) 18 \(x+26) 48 Z",0xF7B92F,Self.ink)
        }
        shelf(-14,132,104); shelf(276,132,120)
        shelf(-14,214,84); shelf(292,214,104)
    }
    private mutating func bar() {
        box(-10,312,380,80,0,0x2FA38A,Self.ink)
        box(-10,300,380,22,4,0x6FE0C4,Self.ink)
        for x in stride(from:20.0,to:360,by:64) { box(x,336,40,60,4,0x268571,Self.ink,3) }
    }
    /// What each customer puts on the counter.
    private mutating func item(_ who: Int, _ mood: Feeling) {
        let ink = Self.ink, done = mood == .pleased
        switch who {
        case 0: at(64,276) { b in b.path("M -16 24 L -16 -4 L 16 -4 L 16 24 Z",0x8B2FC9,ink); b.box(-7,-30,14,26,3,ink) }
        case 1:
            at(286,262) { b in
                b.path("M -22 -26 L 22 -26 L 16 38 L -16 38 Z",Self.white,ink)
                b.path("M -19 0 L 19 0 L 17 20 L -17 20 Z",Self.red)
                b.path("M 4 -26 L 12 -52 L 24 -56",nil,ink,9); b.path("M 4 -26 L 12 -52 L 24 -56",nil,0xF7B92F,4)
                if done { for (x,y,r) in [(-14.0,-38.0,5.0),(-4,-52,4),(-20,-58,6),(-8,-72,5)] { b.oval(x,y,r,r,0xBFE6FF,ink,3) } }
            }
        case 2:
            at(284,254) { b in
                b.box(-9,-34,18,14,3,ink)
                b.box(-20,-22,40,68,12,0xB9D7EA,ink)
                b.box(-16,done ? -12 : 38,32,done ? 54 : 4,done ? 8 : 2,done ? 0x3EA6FF : 0xB9D7EA)
            }
        case 3:
            at(284,280) { b in
                for (x,y) in [(-26.0,2.0),(22,4),(-2,-12)] {
                    b.path("M \(x) \(y-26) C \(x+12) \(y-24) \(x+24) \(y+2) \(x+16) \(y+14) C \(x+8) \(y+24) \(x-8) \(y+24) \(x-16) \(y+14) C \(x-24) \(y+2) \(x-12) \(y-24) \(x) \(y-26) Z",done ? 0x3E4A2A : 0x6DB24A,ink)
                    b.oval(x-5,y-8,4,6,Self.white,nil,0,0.5)
                }
            }
        default:
            at(180,284) { b in
                for (x,y,c) in [(-34.0,-8.0,0x6DB24A as UInt32),(-14,-16,0x8FD05F),(10,-15,0x6DB24A),(32,-8,0x8FD05F),(0,-6,0xF23A32),(-22,-4,0xF23A32)] { b.oval(x,y,15,12,c,ink) }
                b.path("M -56 -4 L 56 -4 C 50 34 -50 34 -56 -4 Z",Self.white,ink)
            }
        }
    }
    static func counter(_ who: Int, _ mood: Feeling) -> Art {
        make { a in
            a.shop()
            a.at(180,[146.0,176,158,162,176][who],who == 1 ? 0.86 : 0.98) { $0.customer(who,mood) }
            a.bar()
            a.item(who,mood)
            if mood == .annoyed { a.at(who == 0 ? 92 : 268,84) { $0.path("M -12 -12 C -4 -4 -4 4 -12 12 M 12 -12 C 4 -4 4 4 12 12 M -12 -12 C -4 -4 4 -4 12 -12 M -12 12 C -4 4 4 4 12 12",nil,red,5) } }
        }
    }
    static let crowd = make { a in
        a.shop()
        for (who,x,y) in [(3,62.0,196.0),(4,180,150),(2,298,196)] { a.at(x,y,0.68) { $0.customer(who,.pleased) } }
        for (who,x,y) in [(0,112.0,232.0),(1,252,246)] { a.at(x,y,0.62) { $0.customer(who,.pleased) } }
        a.bar()
    }
    /// The bottle filling up. The line sits at a level of one.
    static func filling(_ level: Double, _ color: UInt32) -> Art {
        make { a in
            a.shop()
            a.bar()
            let top = 292.0, high = 150.0, h = min(1.25,level)*high
            a.path("M 142 50 L 142 78 C 142 92 112 92 112 118 L 112 274 C 112 290 124 300 140 300 L 220 300 C 236 300 248 290 248 274 L 248 118 C 248 92 218 92 218 78 L 218 50 Z",white,nil,0,0.22)
            if h > 0.5 {
                let y = top-h
                a.path("M 118 \(y) C 150 \(y-4) 210 \(y+4) 242 \(y) L 242 278 C 242 288 234 294 224 294 L 136 294 C 126 294 118 288 118 278 Z",color,nil,0,0.9)
                for (i,x) in [140.0,166,198,222].enumerated() { let by = top-14-Double(i%3)*h*0.24; if by > y+10 { a.oval(x,by,5,5,white,nil,0,0.55) } }
            }
            a.path("M 142 44 L 142 78 C 142 92 112 92 112 118 L 112 274 C 112 290 124 300 140 300 L 220 300 C 236 300 248 290 248 274 L 248 118 C 248 92 218 92 218 78 L 218 44 Z",nil,ink,7)
            a.box(134,34,92,16,6,white,ink)
            a.path("M 104 142 L 256 142",nil,0xF7B92F,5)
            a.path("M 264 142 L 280 132 L 280 152 Z",0xF7B92F,ink,3)
            a.path("M 128 130 L 128 250",nil,white,7,0.6)
            if level >= 1.249 { for (x,y) in [(96.0,60.0),(264,64),(84,96),(274,104)] { a.oval(x,y,7,9,color,ink,3) } }
        }
    }
}

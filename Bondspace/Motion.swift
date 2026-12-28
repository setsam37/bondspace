import Foundation
import simd

// MARK: - Phase 4 • one continuously running molecular body
// Every sandbox molecule is a set of masses joined by springs and angle
// restraints. The same body idles, follows a finger, recoils from a new bond
// and settles after an undo. Distances use the sketch's angstrom scale. Time
// and force constants are chosen for visible, stable feedback, not measured.
final class LiveBody {
    private struct Spring { let i,j:Int; let rest,k:Float }
    private struct Bend { let i,j,k:Int; let cosine:Float }
    private struct Near { let i,j:Int; let radius:Float; let attract:Bool }

    let ids:[Int]
    private let index:[Int:Int]
    private let mass:[Float]
    private let radius:[Float]
    private let part:[Int]
    private let parts:[[Int]]
    private let polar:[Bool]
    private let donor:[Int]
    private let ar:Bool
    private var springs = [Spring]()
    private var bends = [Bend]()
    private var near = [Near]()
    private var pos:[Point3]
    private var vel:[Point3]
    private var rest:[Point3]
    private var goal:[Point3]
    private var force:[Point3]
    private var lead:Int?
    private var sway:Float = 0
    private var glide:Float = 0
    private var time:Float = 0
    private var carry:Double = 0
    private var seed:UInt32 = 0x2545F491
    private let step:Double = 1/180
    /// 0 is the quiet idle level, 1 the top of the thermal motion slider.
    var heat:Float = 0

    init(_ g:Bench,ar:Bool,pose:[Int:Point3] = [:],velocity:[Int:Point3] = [:]) {
        let world = PullDynamics.world(g,ar:ar)
        let order = g.sites.keys.sorted()
        let lookup = Dictionary(uniqueKeysWithValues:order.enumerated().map{($0.element,$0.offset)})
        ids = order
        index = lookup
        self.ar = ar
        mass = order.map{g.sites[$0]!.mass}
        radius = order.map{g.sites[$0]!.atom.radius}
        polar = order.map{["O","N","F"].contains(g.sites[$0]!.element)}
        donor = order.map { i in
            guard g.sites[i]!.element == "H",let d = g.neighbors(i).first,
                  ["O","N","F"].contains(g.sites[d]!.element) else { return -1 }
            return lookup[d]!
        }
        parts = g.parts.map{$0.map{lookup[$0]!}}
        var owner = [Int](repeating:0,count:order.count)
        for (n,list) in parts.enumerated() { for i in list { owner[i] = n } }
        part = owner
        rest = order.map{world[$0]!}
        goal = rest
        pos = order.map{pose[$0] ?? world[$0]!}
        vel = order.map{velocity[$0] ?? .zero}
        force = [Point3](repeating:.zero,count:order.count)
        for b in g.edges {
            let i = lookup[b.a]!, j = lookup[b.b]!
            springs.append(Spring(i:i,j:j,rest:simd_distance(rest[i],rest[j]),
                                  k:1800+Float(b.reference(g) ?? 350)*4.6))
        }
        for id in order {
            let ns = g.neighbors(id), j = lookup[id]!
            for a in ns {
                for c in ns where a < c {
                    let i = lookup[a]!, k = lookup[c]!
                    let u = rest[i]-rest[j], v = rest[k]-rest[j]
                    bends.append(Bend(i:i,j:j,k:k,cosine:simd_dot(u,v)/max(0.0001,simd_length(u)*simd_length(v))))
                }
            }
        }
        // A large change of shape, such as an undone break, glides home first
        // and hands over to the bonds once the atoms are near their places.
        if unrest > 0.7 { glide = 1 }
    }

    var positions:[Int:Point3] { Dictionary(uniqueKeysWithValues:ids.indices.map{(ids[$0],pos[$0])}) }
    var velocities:[Int:Point3] { Dictionary(uniqueKeysWithValues:ids.indices.map{(ids[$0],vel[$0])}) }
    /// Largest distance between an atom and its resting place.
    var unrest:Float { ids.indices.reduce(Float.zero){max($0,simd_distance(pos[$1],rest[$1]))} }

    /// Move the resting shape under a finger. The held atom keeps up with the
    /// touch and the others lag a little, so the molecule flexes as it travels.
    func follow(_ world:[Int:Point3],lead id:Int?,carry share:Float = 0.72) {
        lead = id.flatMap{index[$0]}
        for (n,i) in ids.enumerated() {
            guard let p = world[i] else { continue }
            pos[n] += (p-rest[n])*(n == lead ? 1 : share)
            rest[n] = p
        }
    }
    func letGo() { lead = nil }

    /// Equal and opposite impulses along a new bond, plus a small recoil of the
    /// receiving molecule. The springs carry the wave from there.
    func kick(_ a:Int,_ b:Int,strength:Float) {
        guard let i = index[a],let j = index[b] else { return }
        let d = pos[j]-pos[i], n = simd_length(d)
        guard n > 0.001 else { return }
        let axis = d/n, s = min(1,max(0,strength))
        let reduced = mass[i]*mass[j]/(mass[i]+mass[j])
        let impulse = axis*(reduced*(7+7*s))
        vel[j] -= impulse/mass[j]
        vel[i] += impulse/mass[i]
        for k in parts[part[i]] where k != j { vel[k] -= axis*(1.3+1.5*s) }
    }
    /// A solved puzzle swells outward once and rings back to rest.
    func bloom(_ strength:Float) {
        for list in parts where list.count > 1 {
            let c = list.reduce(Point3.zero){$0+pos[$1]}/Float(list.count)
            for i in list {
                let d = pos[i]-c, n = simd_length(d)
                if n > 0.05 { vel[i] += d/n*(15*strength) }
            }
        }
    }
    func poke(_ id:Int,_ v:Point3) {
        if let i = index[id] { vel[i] += v }
    }

    func advance(_ seconds:Double) {
        let dt = min(0.05,max(0,seconds))
        guard dt > 0,!ids.isEmpty else { return }
        carry += dt
        prepare(Float(dt))
        while carry+1e-10 >= step {
            integrate(Float(step))
            carry -= step
        }
    }

    // Slow whole-body sway and the list of close contacts change once a frame.
    private func prepare(_ dt:Float) {
        let quiet:Float = lead == nil ? 1 : 0
        sway += (quiet-sway)*(1-exp(-2.2*dt))
        for (n,list) in parts.enumerated() {
            if list.count < 2 { for i in list { goal[i] = rest[i] }; continue }
            let c = list.reduce(Point3.zero){$0+rest[$1]}/Float(list.count)
            let phase = Float(n)*1.9
            let size = (0.030+0.035*heat)*sway
            let turn = simd_quatf(angle:size*sin(0.83*time+phase),axis:[0,1,0])
            let tilt = simd_quatf(angle:ar ? 0 : 0.7*size*sin(0.61*time+phase+1),axis:[1,0,0])
            let q = turn*tilt
            for i in list { goal[i] = c+q.act(rest[i]-c) }
        }
        near.removeAll(keepingCapacity:true)
        guard parts.count > 1 else { return }
        for i in ids.indices {
            for j in ids.indices where j > i && part[i] != part[j] {
                let r = simd_distance(pos[i],pos[j])
                if r > 3.1 { continue }
                var bonded = false
                for (h,x) in [(i,j),(j,i)] where donor[h] >= 0 && polar[x] {
                    let u = pos[h]-pos[donor[h]], v = pos[x]-pos[h]
                    if r > 1.35 && r < 2.75 && simd_dot(u,v) > 0.68*simd_length(u)*r { bonded = true }
                }
                near.append(Near(i:i,j:j,radius:min(simd_distance(rest[i],rest[j]),radius[i]+radius[j]+0.18),attract:bonded))
            }
        }
    }
    private func noise() -> Float {
        // Sum of three uniform samples, close enough to a unit normal here.
        var total:Float = 0
        for _ in 0..<3 {
            seed ^= seed << 13; seed ^= seed >> 17; seed ^= seed << 5
            total += Float(seed)/Float(UInt32.max)*2-1
        }
        return total
    }
    private func integrate(_ dt:Float) {
        time += dt
        let damping:Float = 6.6
        let kT:Float = 0.05 + 0.85*heat*heat
        if glide > 0 { glide = max(0,glide-dt/0.42) }
        let bond = 1-glide*glide*(3-2*glide)
        for i in ids.indices {
            let held = i == lead
            let k:Float = held ? 1500 : 150+280*glide, c:Float = held ? 62 : damping+26*glide
            force[i] = mass[i]*(k*(goal[i]-pos[i])-c*vel[i])
        }
        for s in springs {
            let d = pos[s.j]-pos[s.i], n = max(0.0001,simd_length(d)), u = d/n
            // Soften very long stretches, such as an undo that closes a gap.
            let x = max(-0.5,min(0.6,n-s.rest))
            let f = u*(bond*(s.k*x+3.8*simd_dot(vel[s.j]-vel[s.i],u)))
            force[s.i] += f
            force[s.j] -= f
        }
        for b in bends {
            let a = pos[b.i]-pos[b.j], c = pos[b.k]-pos[b.j]
            let u = max(0.15,simd_length(a)), v = max(0.15,simd_length(c))
            let x = a/u, y = c/v, cosine = simd_dot(x,y)
            let f:Float = -760*bond*(cosine-b.cosine)
            let one = (y-x*cosine)*(f/u), two = (x-y*cosine)*(f/v)
            force[b.i] += one
            force[b.k] += two
            force[b.j] -= one+two
        }
        for c in near {
            let d = pos[c.j]-pos[c.i], n = max(0.001,simd_length(d))
            var f = 1400*min(0,n-c.radius)
            if c.attract && n > 1.8 { f += 46*(n-1.8) }
            if f == 0 { continue }
            force[c.i] += d*(f/n)
            force[c.j] -= d*(f/n)
        }
        for i in ids.indices {
            var v = vel[i]+force[i]*(dt/mass[i])
            if i != lead {
                let kick = sqrt(2*damping*kT*dt/mass[i])
                v += Point3(noise(),ar ? 0 : noise(),noise())*kick
            }
            let speed = simd_length(v)
            if speed > 32 { v *= 32/speed }
            vel[i] = v
            pos[i] += v*dt
        }
        for s in springs {
            let d = pos[s.j]-pos[s.i], n = simd_length(d), low = s.rest*0.78
            if n >= low || glide > 0 { continue }
            let u = n > 0.0001 ? d/n : Point3(0,1,0)
            let a = mass[s.j]/(mass[s.i]+mass[s.j])
            pos[s.i] -= u*((low-n)*a)
            pos[s.j] += u*((low-n)*(1-a))
            let speed = simd_dot(vel[s.j]-vel[s.i],u)
            if speed < 0 {
                vel[s.i] += u*(speed*a)
                vel[s.j] -= u*(speed*(1-a))
            }
        }
    }
}

// MARK: - Hold, then drag
enum Grip {
    /// Pick the bond a held atom is being pulled away from. Each candidate is
    /// the on-screen vector from a neighbor to the held atom.
    static func anchor(_ drag:SIMD2<Float>,_ candidates:[(id:Int,away:SIMD2<Float>)]) -> Int? {
        func size(_ v:SIMD2<Float>) -> Float { (v.x*v.x+v.y*v.y).squareRoot() }
        let n = size(drag)
        guard n > 0.001 else { return nil }
        var best:Int?, score:Float = 0.18
        for c in candidates {
            let m = size(c.away)
            // A bond seen end-on has no useful direction. Offer it last.
            let s = m < 12 ? 0.25 : (drag.x*c.away.x+drag.y*c.away.y)/(n*m)
            if s > score { best = c.id; score = s }
        }
        return best
    }
}

// MARK: - Energy bookkeeping
extension Bench {
    /// Sum of reference bond energies, or nil if any bond is not in the table.
    var bondEnergy:Int? {
        var total = 0
        for b in edges {
            guard let e = b.reference(self) else { return nil }
            total += e
        }
        return total
    }
    /// Energy released going from another sketch to this one. Upgrading C–C to
    /// C=C counts only the difference between the two averages.
    func released(from old:Bench) -> Int? {
        let kept = Set(old.edges.map{[min($0.a,$0.b),max($0.a,$0.b),$0.order]})
        let now = Set(edges.map{[min($0.a,$0.b),max($0.a,$0.b),$0.order]})
        var total = 0
        for b in edges where !kept.contains([min(b.a,b.b),max(b.a,b.b),b.order]) {
            guard let e = b.reference(self) else { return nil }
            total += e
        }
        for b in old.edges where !now.contains([min(b.a,b.b),max(b.a,b.b),b.order]) {
            guard let e = b.reference(old) else { return nil }
            total -= e
        }
        return total
    }
    /// Names for common fragments with open sites. A sketch cannot tell a
    /// radical from an ion, so these are group names only.
    func groupName(_ ids:[Int]) -> String? {
        let open = ids.filter{free($0) > 0}
        guard open.count == 1,free(open[0]) == 1,let e = sites[open[0]]?.element else { return nil }
        switch (formula(ids),e) {
        case ("HO","O"): return "Hydroxyl"
        case ("CH₃","C"): return "Methyl"
        case ("C₂H₅","C"): return "Ethyl"
        case ("CH₃O","O"): return "Methoxy"
        case ("CH₃O","C"): return "Hydroxymethyl"
        case ("C₂H₅O","O"): return neighbors(open[0]).contains{sites[$0]?.element == "C"} ? "Ethoxy" : nil
        case ("H₂N","N"): return "Amino"
        default: return nil
        }
    }
}

extension Timeline {
    /// Turning a model to look at it is not an edit. Turn the saved steps too,
    /// so undo changes the chemistry and never the viewpoint.
    mutating func turn(_ ids:[Int],_ q:simd_quatf,about c:Point3) {
        let moving = Set(ids)
        func turned(_ g:Bench) -> Bench {
            var out = g
            for list in g.parts where !moving.isDisjoint(with:list) {
                for i in list { out.sites[i]!.p = c+q.act(g.sites[i]!.p-c) }
            }
            return out
        }
        past = past.map(turned)
        future = future.map(turned)
    }
    mutating func shift(_ d:Point3) {
        func moved(_ g:Bench) -> Bench {
            var out = g
            out.shift(Array(g.sites.keys),d)
            return out
        }
        past = past.map(moved)
        future = future.map(moved)
    }
}

// MARK: - Procedural sound
// Short sounds are rendered once into sample arrays. No audio files ship.
enum Tone:CaseIterable {
    case pickup,single,double,triple,rupture,reject,place,win
    var seconds:Double {
        switch self {
        case .pickup: return 0.09
        case .place: return 0.12
        case .single: return 0.16
        case .double: return 0.28
        case .triple: return 0.70
        case .rupture: return 0.46
        case .reject: return 0.26
        case .win: return 0.95
        }
    }
    static func bond(_ order:Int) -> Tone { order >= 3 ? .triple : order == 2 ? .double : .single }
    func samples(_ rate:Double) -> [Float] {
        let count = Int(seconds*rate)
        var state:UInt32 = 0x9E3779B9, last = 0.0
        func hiss() -> Double {
            state ^= state << 13; state ^= state >> 17; state ^= state << 5
            return Double(state)/Double(UInt32.max)*2-1
        }
        return (0..<count).map { n in
            let t = Double(n)/rate, w = 2*Double.pi*t
            var y = 0.0
            switch self {
            case .pickup: y = 0.42*sin(w*(420+2600*t))*exp(-42*t)
            case .place: y = 0.34*sin(w*(330-600*t))*exp(-34*t)
            case .single: y = 0.42*sin(w*1180)*exp(-46*t) + 0.26*sin(w*2360)*exp(-80*t) + 0.24*hiss()*exp(-260*t)
            case .double: y = 0.52*sin(w*(430-160*t))*exp(-19*t) + 0.24*sin(w*860)*exp(-34*t) + 0.30*hiss()*exp(-190*t)
            case .triple:
                y = 0.46*sin(w*196)*exp(-6.5*t) + 0.24*sin(w*294)*exp(-7.5*t)
                y += 0.15*sin(w*588)*exp(-11*t) + 0.30*hiss()*exp(-170*t)
            case .rupture:
                // A small click, then a tone that sinks as the energy drains away.
                last += 0.55*(hiss()-last)
                y = 0.34*last*exp(-90*t) + 0.24*sin(w*(310-230*t))*exp(-6*t)
            case .win:
                // Three rising notes, the last one left to ring.
                for (n,f) in [523.25,659.25,783.99].enumerated() {
                    let u = t-0.10*Double(n)
                    if u > 0 { y += (0.20*sin(2*Double.pi*f*u)+0.06*sin(4*Double.pi*f*u))*(1-exp(-300*u))*exp(-(n == 2 ? 5.0 : 9.0)*u) }
                }
            case .reject:
                let u = t < 0.11 ? t : t-0.11
                y = (t < 0.11 ? 0.30 : 0.20)*sin(2*Double.pi*u*(210-300*u))*exp(-26*u)
            }
            // Short fades keep the first and last sample silent.
            let edge = min(1,min(t/0.0015,(seconds-t)/0.012))
            return Float(max(-1,min(1,y*max(0,edge))))
        }
    }
}

/// How strongly the phone taps. Forming a bond is the payoff. Breaking one is
/// a cost, so it is always the weaker of the two.
enum Feel {
    static func form(_ order:Int,_ energy:Int) -> Float {
        let gain = Float(min(1,max(0,Double(energy)/850)))
        return order >= 3 ? 1 : order == 2 ? 0.88+0.10*gain : 0.76+0.16*gain
    }
    static func rupture(_ energy:Int) -> Float { 0.40+0.14*Float(min(1,max(0,Double(energy)/850))) }
}

/// Skips every other frame of the idle wobble, which is too small and slow to
/// need all of them. Time from a skipped frame is carried into the next.
struct Pace {
    private var carried = 0.0
    private var calm = 0.0
    mutating func step(_ dt:Double,busy:Bool) -> Double? {
        calm = busy ? 0 : calm+dt
        carried += dt
        if calm > 0.5 && carried < 1.0/45 { return nil }
        defer { carried = 0 }
        return carried
    }
}

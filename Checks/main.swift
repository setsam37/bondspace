import Foundation
let data = try Data(contentsOf: URL(fileURLWithPath: "Bondspace/Structures.json"))
let catalog = try Structure.decode(data)
let expected = ["CCHHHHOO","CCCCCCHHHHHHHHOOOOOOO","HHO","CHOOO","CCCCCCCCHHHHHHHHHHNNNNOO","CCCHHHHHHOO","CCCCHHHHHHHHOO","CCCCHHHHHHHH","CCCCHHHHHHHH","COO","CCHHHOO"]
precondition(catalog.count == expected.count)
for (i,m) in catalog.enumerated() {
    precondition(m.id == i && m.diameter > 0)
    precondition(m.atoms.map(\.e).sorted().joined() == expected[i],m.name)
    var valence = Array(repeating:0,count:m.atoms.count)
    for b in m.bonds {
        let d = m.atoms[b.a].position - m.atoms[b.b].position
        let length = sqrt(d.x*d.x+d.y*d.y+d.z*d.z)
        precondition((0.87...1.65).contains(length))
        valence[b.a] += b.order
        valence[b.b] += b.order
    }
    for (index,a) in m.atoms.enumerated() {
        let expected = (m.id == 3 && index == 4) || (m.id == 10 && index == 3) ? 1 : ["C":4,"H":1,"N":3,"O":2][a.e]!
        precondition(valence[index] == expected,m.name)
        if index > 0 && Structure.builds.contains(m.id) {
            let edge = m.bonds.first { $0.b == index && $0.a < index }
            precondition(edge?.energy(m) != nil)
        }
    }
}
precondition(Structure.matches("DISTILLED WHITE VINEGAR") == [0])
precondition(Structure.matches("Arm & Hammer baking soda") == [3])
precondition(Structure.matches("unknown") == [])
precondition(Structure.matches("coffee / water") == [2,4])
for a in 1...8 {
    for b in 1...8 {
        let r = Reaction(acid:a,bicarbonate:b)
        precondition(r.yieldCount == min(a,b))
        precondition((a-r.yieldCount)*(b-r.yieldCount)==0)
    }
}
print("Passed 11 structure and valence checks, all guided bond steps, label matching and 64 reactant ratios.")

import simd

var cases = 0
for m in catalog {
    let scale: Float = 0.235/m.diameter
    for count in 1...m.atoms.count {
        let spheres = m.atoms.prefix(count).map { ContactSphere(center:$0.position*scale,radius:$0.radius*scale) }
        for yaw in stride(from:Float(-3),through:3,by:0.5) {
            for pitch in stride(from:Float(-1.5),through:1.5,by:0.5) {
                let q = simd_quatf(angle:pitch,axis:[1,0,0]) * simd_quatf(angle:yaw,axis:[0,1,0])
                let up = q.inverse.act(SIMD3<Float>(0,1,0))
                let lift = ContactSphere.lift(spheres,up:up)
                for zoom in [Float(0.45),1,2.2] {
                    let bottom = spheres.map { atom in
                        (q.act(atom.center + lift*up).y - atom.radius) * zoom
                    }.min()!
                    precondition(abs(bottom) < 0.00001, "Gap or penetration on " + m.name)
                    cases += 1
                }
            }
        }
    }
}
print("Passed \(cases) tabletop contact checks for partial and complete models.")
var last = 0
for energy in [347,358,413,467,614,745] {
    let burst = BurstProfile(energy)
    print(energy,burst.rays,burst.waves,burst.duration)
    precondition(burst.rays > last)
    last = burst.rays
}
precondition(BurstProfile(745).rays >= 4 * BurstProfile(347).rays)
precondition(BurstProfile(614).waves == 2 && BurstProfile(745).waves == 3)

// Sandbox regression checks.
var ethanol = Bench.starter
precondition(ethanol.free(1) == 2 && ethanol.fill())
precondition(ethanol.formula(ethanol.focus) == "C₂H₆O")
precondition(ethanol.label(ethanol.focus,catalog) == "Ethanol")
precondition(ethanol.sites.count == 9 && !ethanol.append("C",to:0,order:1))
precondition(!ethanol.attach(0,1,order:2) && !ethanol.attach(0,0,order:1))
var ether = Bench()
ether.insert("C",at:.zero)
precondition(ether.append("O",to:0,order:1))
precondition(ether.append("C",to:1,order:1) && ether.fill())
precondition(ether.formula(ether.focus) == "C₂H₆O" && ether.label(ether.focus,catalog) == "Dimethyl ether")
var history = Timeline()
history.save(ethanol)
ethanol.split(ethanol.edges[1],by:[0,2.5,0])
precondition(ethanol.parts.count == 2 && ethanol.free(1) == 1 && ethanol.free(2) == 1)
ethanol = history.travel(ethanol,redo:false)
precondition(ethanol.parts.count == 1 && ethanol.label(ethanol.focus,catalog) == "Ethanol")
ethanol = history.travel(ethanol,redo:true)
precondition(ethanol.parts.count == 2 && ethanol.attach(1,2,order:1))
precondition(ethanol.duplicate() && ethanol.parts.count == 2)
precondition(ethanol.parts.allSatisfy{ethanol.label($0,catalog) == "Ethanol"})
var orderTest = Bench()
orderTest.insert("C",at:.zero)
precondition(orderTest.append("C",to:0,order:1))
let weak = orderTest.edges[0].pullDistance(orderTest)
precondition(orderTest.attach(0,1,order:2))
let medium = orderTest.edges[0].pullDistance(orderTest)
precondition(orderTest.attach(0,1,order:3))
precondition(weak < medium && medium < orderTest.edges[0].pullDistance(orderTest))
precondition(orderTest.fill() && orderTest.label(orderTest.focus,catalog) == "Ethyne")
precondition(Bond.potential(0) == 0 && Bond.potential(1) > 0.94)
var atoms = Bench()
atoms.insert("O",at:.zero)
atoms.insert("O",at:[2,0,0])
precondition(!atoms.move([0],by:[1.5,0,0],avoid:true))
precondition(atoms.attach(0,1,order:2))
for m in catalog {
    var graph = Bench()
    precondition(graph.addModel(m,at:.zero))
    precondition(graph.focus.allSatisfy{graph.free($0) == 0},m.name)
    if m.id == 7 { precondition(graph.label(graph.focus,catalog).hasPrefix("cis")) }
    if m.id == 8 { precondition(graph.label(graph.focus,catalog).hasPrefix("trans")) }
    if m.id == 3 || m.id == 10 { precondition(graph.edges.filter{graph.delocalized($0)}.count == 2) }
    precondition(graph.label(graph.focus,catalog) != "Custom structure",m.name)
}
for element in Site.capacity.keys {
    var graph = Bench()
    graph.insert(element,at:.zero)
    precondition(graph.fill())
    for p in graph.sites.values {
        precondition(p.p.x.isFinite && p.p.y.isFinite && p.p.z.isFinite)
    }
    precondition(graph.focus.allSatisfy{graph.free($0) == 0})
}
print("Sandbox passed isomers, charge, valence, bond orders, split, rejoin, history, copying, sterics and all 11 imports.")

// Phase 2. Lock hysteresis, invalid drops, cancellation and preview/commit parity.
func sample(_ d:Double,_ slots:Int = 1,_ id:Int = 0) -> SnapSite {
    SnapSite(id:id,distance:d,radius:15,available:slots)
}
func snap(_ candidates:[SnapSite],_ lock:Int? = nil,_ order:Int = 1) -> Magnet {
    Magnet.resolve(candidates,element:"H",order:order,locked:lock)
}
precondition(snap([sample(80)]).target == nil)
precondition(snap([sample(65)]).target == 0)
precondition(snap([sample(65)]).strength < snap([sample(50)]).strength)
precondition(snap([sample(50)]).strength < snap([sample(15)]).strength)
precondition(snap([sample(70)],0).target == 0 && snap([sample(80)],0).target == nil)
precondition(snap([sample(3,0),sample(24,1,2)]).blocked == 0)
precondition(snap([sample(1,4)],nil,2).blocked == 0)
precondition(snap([sample(60),sample(33,1,2)]).target == 2)
let skeleton = Bench.starter
for ar in [false,true] {
    let before = skeleton.drawnPosition(2,ar:ar)!
    var next = skeleton.staging("H",at:2,order:1,ar:ar)!
    let after = next.drawnPosition(2,ar:ar)!
    precondition(skeleton.sites.count == 3 && skeleton.free(2) == 1)
    precondition(next.sites.count == 4 && next.free(2) == 0)
    precondition(abs(after.x-before.x)<0.0001)
    if ar { precondition(abs(after.z-before.z)<0.0001) }
    precondition(next.insight(next.focus,catalog:catalog).counts[.alcohol] == 1)
    precondition(next.insight(next.focus,catalog:catalog).use == nil)
    precondition(next.fill())
    precondition(next.label(next.focus,catalog) == "Ethanol")
    precondition(next.staging("H",at:2,order:1,ar:ar) == nil)
    precondition(next.insight(next.focus,catalog:catalog).use != nil)
    if ar {
        let floor = next.focus.map{next.drawnPosition($0,ar:true)!.y-next.sites[$0]!.atom.radius}.min()!
        precondition(abs(floor) < 0.0001)
    }
}
var separate = skeleton
let loose = separate.insert("H",at:[4,0,0])!
let bonded = separate.staging("H",at:2,order:1,ar:false,loose:loose)!
precondition(bonded.sites.count == separate.sites.count && bonded.parts.count == 1)
precondition(ether.insight(ether.focus,catalog:catalog).families == [.ether])
for i in [0,1,2,3,5,7,10] {
    var g = Bench()
    precondition(g.addModel(catalog[i],at:.zero))
    let info = g.insight(g.focus,catalog:catalog)
    switch i {
    case 0,5: precondition(info.families == [.acid] && info.use != nil)
    case 1: precondition(info.counts[.acid] == 3 && info.counts[.alcohol] == 1 && info.combination != nil)
    case 2,3: precondition(info.families.isEmpty)
    case 7: precondition(info.families == [.alkene])
    case 10: precondition(info.families == [.carboxylate])
    default: break
    }
}
func sketch(_ spec:[(Int,String,Int)]) -> Bench {
    var b = Bench()
    b.insert("C",at:.zero)
    for (i,e,n) in spec { precondition(b.append(e,to:i,order:n)) }
    if b.focus.contains(where:{b.free($0)>0}) { precondition(b.fill()) }
    return b
}
let examples:[(Family,[(Int,String,Int)])] = [
    (.ester,[(0,"C",1),(1,"O",2),(1,"O",1),(3,"C",1),(4,"C",1)]),
    (.amide,[(0,"C",1),(1,"O",2),(1,"N",1)]),
    (.ketone,[(0,"C",1),(1,"O",2),(1,"C",1)]),(.aldehyde,[(0,"O",2)]),
    (.amine,[(0,"N",1)]),(.thiol,[(0,"S",1)]),(.halide,[(0,"Cl",1)]),
    (.nitrile,[(0,"N",3)]),(.alkyne,[(0,"C",3)])]
for (family,spec) in examples {
    let b = sketch(spec)
    precondition(b.insight(b.focus,catalog:catalog).families == [family],family.rawValue)
    if family == .ester || family == .ketone { precondition(b.insight(b.focus,catalog:catalog).use != nil) }
}
print("Phase 2 passed magnetic capture and release, valence rejection, loose atom reuse, AR anchoring and functional group examples.")
precondition(skeleton.insight(skeleton.focus,catalog:catalog).completion?.contains("Ethanol") == true)


// Phase 3 • slow-motion pulls
import simd
func simulatePullChecks() {
    var water = Bench()
    precondition(water.addModel(catalog[2],at:.zero))
    let oh = water.edges[0]
    let originalLength = simd_distance(water.sites[oh.b]!.p,water.sites[oh.a]!.p)
    precondition(Bond.resistance(0.20) > 0.98 && Bond.resistance(1) < 0.15)
    func testRun(_ rate:Int) -> PullDynamics {
        let m = PullDynamics(water,edge:oh,ar:false,path:.share)!
        m.drive(0.60,along:m.axis + Point3(0.25,0.35,0))
        for _ in 0..<rate {m.advance(1.0/Double(rate))}
        return m
    }
    let half = testRun(60)
    let alternate = testRun(30)
    for i in half.ids { precondition(simd_distance(half.pos[i]!,alternate.pos[i]!) < 0.001) }
    let far = water.edges[1].b
    let displacement = simd_distance(half.pos[far]!,half.original[far]!)
    let bend = simd_distance(half.pos[oh.a]!,half.original[oh.a]!)
    precondition(bend > 0.025 && displacement > 0.005)
    precondition(half.release() == nil)
    var minimum = originalLength, maxSpeed:Float = 0
    for _ in 0..<300 {
        half.advance(1.0/180)
        minimum = min(minimum,simd_distance(half.pos[oh.a]!,half.pos[oh.b]!))
        maxSpeed = max(maxSpeed,simd_length(half.velocity[oh.b]!))
    }
    print("O–H rebound",originalLength,minimum,"peak speed",maxSpeed,"coupling",bend,displacement)
    precondition(minimum < originalLength-0.02 && minimum > 0.3)
    precondition(half.done && half.ids.allSatisfy{simd_distance(half.pos[$0]!,half.original[$0]!) < 0.02})
    for path in ElectronPath.allCases {
        let m = PullDynamics(water,edge:oh,ar:false,path:path)!
        precondition(m.electronPath == path)
        m.drive(1,along:m.axis)
        for _ in 0..<30 { m.advance(1.0/60) }
        let split = m.release()!
        precondition(split.parts.count == 2 && split.edges.count == 1 && water.edges.count == 2)
        precondition(m.release() == nil)
        let light = simd_distance(m.target[oh.b]!,m.original[oh.b]!)
        let heavy = simd_distance(m.target[oh.a]!,m.original[oh.a]!)
        precondition(light > 5*heavy)
        let impulse = m.ids.reduce(Point3.zero){$0+(m.target[$1]!-m.original[$1]!)*water.sites[$1]!.mass}
        precondition(simd_length(impulse) < 0.001)
    }
    var weak = Bench()
    for x:Float in [-1.45,1.45] {
        let i = weak.insert("O",at:[x,0,0])!
        for dy:Float in [0,1] {
            let j = weak.insert("H",at:[x+(dy == 0 ? 0.96 : -0.24),dy*0.93,0])!
            weak.edges.append(Bond(a:i,b:j,order:1))
        }
    }
    let coupled = PullDynamics(weak,edge:weak.edges[0],ar:false,path:.share)!
    precondition(coupled.contacts.contains{$0.attraction != nil})
    coupled.drive(0.35,along:coupled.axis)
    for _ in 0..<17 { coupled.advance(1.0/60) }
    precondition(simd_distance(coupled.pos[3]!,coupled.original[3]!) > 0.005)
    var count = 0
    for model in catalog {
        var g = Bench()
        precondition(g.addModel(model,at:.zero))
        for b in g.edges {
            for ar in [false,true] {
                let m = PullDynamics(g,edge:b,ar:ar,path:.fixed)!
                if b.order > 1 { precondition(m.electronPath == nil) }
                var parts = g.parts
                for k in 0..<100 {
                    if k < 25 { m.drive(Float(k)/24,along:m.axis + [0.3,0.1,0.1]) }
                    if k == 25 {
                        let final = m.release()!
                        parts = final.parts
                        precondition(final.edges.count == g.edges.count-1)
                        precondition(parts.count == 1 || parts.count == 2)
                    }
                    m.advance(1.0/36)
                    let points = m.visible()
                    for i in m.ids {
                        let p = points[i]!
                        precondition(simd_length(p) < 35 && simd_length(m.velocity[i]!) < 33)
                    }
                    if ar {
                        for part in parts {
                            let low = part.map{points[$0]!.y-g.sites[$0]!.atom.radius}.min()!
                            // A piece may still be falling just after the break.
                            precondition(low > -0.0001 && (low < 0.0001 || (k >= 25 && k < 75)),"\(low) at \(k)")
                        }
                    }
                }
                precondition(m.done)
                count += 1
            }
        }
    }
    print("Phase 3 passed rebound, recoil, weak coupling, damping and \(count) preview/AR bond pulls.")
}
simulatePullChecks()

func releaseSweep() {
    var minRatio:Float = 1
    var worst = ""
    var residual:Float = 0
    for model in catalog {
        var g = Bench()
        precondition(g.addModel(model,at:.zero))
        for b in g.edges {
            for bond in [b,Bond(a:b.b,b:b.a,order:b.order)] {
                let pull = PullDynamics(g,edge:bond,ar:false,path:.share)!
                pull.drive(0.975,along:pull.axis)
                for _ in 0..<24 { pull.advance(1.0/60) }
                precondition(pull.release() == nil)
                for _ in 0..<90 {
                    pull.advance(1.0/60)
                    for s in pull.springs {
                        let ratio = simd_distance(pull.pos[s.i]!,pull.pos[s.j]!)/s.rest
                        if ratio < minRatio { minRatio = ratio; worst = "\(model.name) \(s.i)–\(s.j)" }
                    }
                }
                for i in pull.ids {
                    residual = max(residual,simd_distance(pull.pos[i]!,pull.target[i]!))
                }
            }
        }
    }
    precondition(minRatio > 0.79 && residual < 0.03)
    print("Near-break sweep • shortest fraction",minRatio,worst,"largest final displacement",residual)
}
releaseSweep()

// Phase 4. A preview may be discarded or committed directly, and the first
// rendered release frame must equal the last pose under the finger.
func checkAssembly() {
    func follow(_ hz:Int) -> Point3 {
        var s = Drift()
        for _ in 0..<(hz/10) { s.follow([2,1,0],dt:1/Float(hz),frequency:34) }
        return s.value
    }
    precondition(simd_distance(follow(30),follow(120)) < 0.0001)
    precondition(simd_distance(follow(60),follow(120)) < 0.0001)
    precondition(Docking.slot([13,9],previous:0,centered:false) == 0)
    precondition(Docking.slot([22,9],previous:0,centered:false) == 1)
    precondition(Docking.slot([30,8],previous:0,centered:true) == 0)
    let push = Docking.push(.zero,clearance:1.2,fallback:[0,0,1])
    precondition(push == Point3(0,0,1.2))
    precondition(Docking.push([2,0,0],clearance:1.2,fallback:[0,1,0]) == .zero)
    precondition(Docking.arrival(0) == 0 && Docking.arrival(0.125)>1 && Docking.arrival(0.5) == 1)
    var carbon = Bench()
    carbon.insert("C",at:.zero)
    let axes = carbon.landingAxes(at:0,element:"H",order:1)
    precondition(axes.count == 4)
    for a in axes {
        for b in axes where a != b { precondition(abs(simd_dot(a,b) + 1/3) < 0.0001) }
    }
    var runs = 0
    for ar in [false,true] {
        for start in axes.indices {
            var g = carbon
            var hist = Timeline()
            for n in 0..<4 {
                let choices = g.landingAxes(at:0,element:"H",order:1)
                precondition(choices.count == 4-n)
                let axis = choices[start % choices.count]
                let candidate = g.staging("H",at:0,order:1,ar:ar,axis:axis)!
                precondition(g.sites.count == n+1 && g.free(0) == 4-n)
                let edge = candidate.edges.last!
                let dest = PullDynamics.world(candidate,ar:ar)
                let vector = dest[edge.b]!-dest[0]!
                precondition(simd_dot(simd_normalize(vector),axis) > 0.98)
                var preview = dest
                preview[edge.b]! += [0.12,0.14,0.1]
                preview[0]!.x += 0.03
                let animation = BondArrival(graph:candidate,from:preview,bond:edge,ar:ar)
                precondition(animation.frame(0) == preview && animation.frame(1) == dest)
                for f in 1...80 {
                    let points = animation.frame(Float(f)/120)
                    if ar {
                        let floor = points.map{$0.value.y-candidate.sites[$0.key]!.atom.radius}.min()!
                        precondition(abs(floor) < 0.0001)
                    }
                    precondition(points.values.allSatisfy{simd_length($0) < 5})
                }
                hist.save(g)
                g = candidate
                runs += 1
            }
            precondition(g.label(g.focus,catalog) == "Methane" && g.free(0) == 0)
            precondition(g.landingAxes(at:0,element:"H",order:1).isEmpty)
            precondition(g.staging("H",at:0,order:1,ar:ar,axis:axes[0]) == nil)
            let final = PullDynamics.world(g,ar:ar)
            g = hist.travel(g,redo:false)
            precondition(g.sites.count == 4 && g.free(0) == 1)
            g = hist.travel(g,redo:true)
            precondition(PullDynamics.world(g,ar:ar) == final)
        }
    }
    for e in Site.capacity.keys {
        for order in 1...3 {
            let options = carbon.landingAxes(at:0,element:e,order:order)
            precondition(options.isEmpty == (order > Site.capacity[e]!))
            for a in options {
                let built = carbon.staging(e,at:0,order:order,ar:false,axis:a)!
                precondition(built.free(0) == 4-order)
                precondition(built.edges.last!.order == order)
                runs += 1
            }
        }
    }
    print("Phase 4 passed \(runs) directed arrivals, free-site rejection, refresh-rate response, preview parity and exact history.")
}
checkAssembly()

// Phase 4 • the continuously running body, energy bookkeeping and sound.
func checkLive() {
    var worst:Float = 0
    for m in catalog {
        for ar in [false,true] {
            var g = Bench()
            precondition(g.addModel(m,at:.zero))
            for heat in [Float(0),1] {
                let body = LiveBody(g,ar:ar)
                body.heat = heat
                var total:Float = 0, light:Float = 0, heavy:Float = 0
                let start = PullDynamics.world(g,ar:ar)
                for _ in 0..<600 {
                    body.advance(1.0/60)
                    let p = body.positions
                    for i in body.ids {
                        let d = simd_distance(p[i]!,start[i]!)
                        precondition(d.isFinite && d < (heat == 0 ? 0.42 : 1.1),"\(m.name) \(heat) \(d)")
                        total += d
                        if g.sites[i]!.element == "H" { light = max(light,d) } else { heavy = max(heavy,d) }
                    }
                    for b in g.edges {
                        let r = simd_distance(p[b.a]!,p[b.b]!)/simd_distance(start[b.a]!,start[b.b]!)
                        precondition(r > 0.77 && r < 1.35,"\(m.name) bond \(r)")
                    }
                }
                precondition(total > 0.5)
                worst = max(worst,heat == 1 ? body.unrest : 0)
            }
        }
    }
    // A new bond's wave reaches the far end and is quiet again by 1.2 s.
    var ethanol = Bench()
    precondition(ethanol.addModel(catalog[0],at:.zero))
    let hydrogen = ethanol.edges.first{ethanol.sites[$0.b]!.element == "H" || ethanol.sites[$0.a]!.element == "H"}!
    let still = LiveBody(ethanol,ar:false), hit = LiveBody(ethanol,ar:false)
    hit.kick(hydrogen.a,hydrogen.b,strength:0.6)
    let steps = ethanol.distances(from:hydrogen.a)
    let far = steps.max{$0.value < $1.value}!.key
    var early:Float = 0, late:Float = 0, tail:Float = 0
    for f in 1...84 {
        still.advance(1.0/60); hit.advance(1.0/60)
        let d = simd_distance(still.positions[far]!,hit.positions[far]!)
        if f < 30 { early = max(early,d) }
        if f > 72 { late = max(late,d) }
        if f > 72 { for i in hit.ids { tail = max(tail,simd_distance(still.positions[i]!,hit.positions[i]!)) } }
    }
    print("Bond wave at far atom",early,"after 1.2 s",late,"any atom",tail)
    precondition(early > 0.05 && tail < 0.05)
    // Dragging: the held atom keeps up, the rest lags, and it settles in place.
    let body = LiveBody(ethanol,ar:false)
    var moved = ethanol
    var lag:Float = 0
    for f in 1...30 {
        moved = ethanol
        moved.shift(moved.focus,[Float(f)*0.12,0,0])
        body.follow(PullDynamics.world(moved,ar:false),lead:0)
        body.advance(1.0/60)
        precondition(simd_distance(body.positions[0]!,moved.sites[0]!.p) < 0.3)
        lag = max(lag,body.unrest)
    }
    body.letGo()
    for _ in 0..<90 { body.advance(1.0/60) }
    print("Drag flex",lag,"settled",body.unrest)
    precondition(lag > 0.05 && lag < 0.9 && body.unrest < 0.2)
    // Undoing a break glides the pieces back together without instability.
    for m in catalog {
        var g = Bench()
        precondition(g.addModel(m,at:.zero))
        for b in g.edges {
            var apart = g
            apart.split(b,by:[2.6,0.4,0])
            let back = LiveBody(g,ar:false,pose:apart.sites.mapValues{$0.p})
            for _ in 0..<120 {
                back.advance(1.0/60)
                precondition(back.positions.values.allSatisfy{simd_length($0) < 30})
            }
            precondition(back.unrest < 0.25,"\(m.name) \(back.unrest)")
        }
    }
    // The bond gives way while the finger is still down, for every bond.
    var slowest:Float = 0
    for m in catalog {
        var g = Bench()
        precondition(g.addModel(m,at:.zero))
        for b in g.edges {
            for bond in [b,Bond(a:b.b,b:b.a,order:b.order)] {
                let pull = PullDynamics(g,edge:bond,ar:false,path:.share)!
                for f in 0..<40 { pull.drive(0.96*Float(f)/40,along:pull.axis); pull.advance(1.0/60) }
                for _ in 0..<40 { pull.advance(1.0/60) }
                precondition(!pull.snapped,"broke early")
                pull.drive(1,along:pull.axis)
                var t:Float = 0
                while !pull.snapped { pull.advance(1.0/60); t += 1.0/60; precondition(t < 0.3) }
                slowest = max(slowest,t)
                precondition(pull.release() != nil)
            }
        }
    }
    print("Every bond snapped under the finger within",slowest,"s of full stretch")
    // Hold then drag picks the bond opposite the pull.
    let around:[(id:Int,away:SIMD2<Float>)] = [(1,[40,0]),(2,[-40,0]),(3,[0,40])]
    precondition(Grip.anchor([10,1],around) == 1 && Grip.anchor([-9,0],around) == 2)
    precondition(Grip.anchor([1,12],around) == 3 && Grip.anchor([0,0],around) == nil)
    precondition(Grip.anchor([-10,0],[(1,[40,0])]) == nil && Grip.anchor([-10,0],[(1,[3,0])]) == 1)
    // Upgrades release only the difference.
    var two = Bench()
    two.insert("C",at:.zero)
    precondition(two.append("C",to:0,order:1))
    let single = two
    precondition(two.attach(0,1,order:2))
    precondition(two.released(from:single) == 267 && single.released(from:two) == -267)
    precondition(single.released(from:single) == 0 && two.bondEnergy == 614)
    var butene = Bench()
    precondition(butene.addModel(catalog[7],at:.zero) && butene.bondEnergy == 4612)
    // Turning is not an edit: undo keeps the viewpoint and the bond lengths.
    var log = Timeline(), now = Bench()
    precondition(now.addModel(catalog[2],at:.zero))
    let whole = now
    log.save(now)
    now.split(now.edges[0],by:[2.5,0,0])
    let q = simd_quatf(angle:0.8,axis:[0,1,0])
    let c = now.center(now.focus), turnedIDs = now.focus
    now.rotate(turnedIDs,q)
    log.turn(turnedIDs,q,about:c)
    let undone = log.travel(now,redo:false)
    precondition(undone.edges.count == 2 && log.past.isEmpty)
    for b in undone.edges {
        precondition(abs(simd_distance(undone.sites[b.a]!.p,undone.sites[b.b]!.p)-simd_distance(whole.sites[b.a]!.p,whole.sites[b.b]!.p)) < 0.0001)
    }
    precondition(simd_distance(undone.sites[0]!.p,whole.sites[0]!.p) > 0.01)
    // Fragments are named by group.
    var water = whole
    water.split(water.edges[0],by:[2.5,0,0])
    let names = Set(water.parts.map{water.label($0,catalog)})
    precondition(names == ["Hydroxyl · 1 open","Hydrogen"],"\(names)")
    for tone in Tone.allCases {
        let s = tone.samples(44100)
        precondition(s.count > 1000 && s.allSatisfy{$0.isFinite && abs($0) <= 1})
        precondition(abs(s[0]) < 0.01 && abs(s[s.count-1]) < 0.02 && s.map{abs($0)}.max()! > 0.1)
    }
    print("Phase 4 live motion, snapping, energy differences, turning and sounds passed.")
}
checkLive()

func checkDiscovery() {
    var comparisons = 0
    for entry in Compound.library {
        let g = entry.model
        precondition(g.label(g.focus,catalog) == entry.name,entry.name)
        precondition(g.focus.allSatisfy { g.free($0) == 0 })
        let notes = g.insight(g.focus,catalog:catalog)
        for family in notes.families {
            precondition(notes.members[family]!.isSubset(of:Set(g.focus)))
            precondition(!notes.members[family]!.isEmpty)
        }
        for alternative in entry.alternatives {
            var start = g
            let selection = start.selected
            precondition(start.addModel(catalog[2],at:[5,0,0]))
            start.selected = selection
            let changed = start.rearranged(as:alternative)!
            precondition(changed.sites.mapValues(\.element) == start.sites.mapValues(\.element))
            precondition(changed.focus == start.focus)
            precondition(changed.formula(changed.focus) == entry.formula)
            precondition(changed.label(changed.focus,catalog) == alternative.name)
            precondition(changed.parts.last == start.parts.last)
            for i in start.parts.last! { precondition(changed.sites[i]!.p == start.sites[i]!.p) }
            let back = changed.rearranged(as:entry)!
            precondition(back.label(back.focus,catalog) == entry.name)
            comparisons += 1
        }
    }
    var alcohol = Bench.starter
    precondition(alcohol.fill())
    let group = alcohol.insight(alcohol.focus,catalog:catalog).members[.alcohol]!
    precondition(group.count == 3 && group.contains(2))
    precondition(alcohol.shape(at:2) == "Bent")
    precondition(alcohol.shape(at:0)!.hasPrefix("Tetrahedral") && alcohol.angles(at:0).count == 6)
    precondition(alcohol.rearranged(as:Compound.named("Acetone")!) == nil)
    var acid = Bench()
    precondition(acid.addModel(catalog[1],at:.zero))
    let groups = acid.insight(acid.focus,catalog:catalog)
    precondition(groups.members[.acid]?.count == 12 && groups.members[.alcohol]?.count == 3)
    print("Phase 5 passed \(Compound.library.count) reference structures, \(comparisons) isomer comparisons, group membership and geometry.")
}

func checkReactions() {
    var trials = 0
    for r in Experiment.all {
        precondition(r.balanced(r.ratio) && r.balanced(r.ratio.map { $0*2 }))
        precondition(!r.balanced([]) && !r.balanced(r.ratio.map{_ in 0}))
        var invalid = r.ratio
        invalid[0] += 1
        precondition(!r.balanced(invalid))
        var t = Trial(r)
        t.energy = t.barrier - 1
        precondition(t.blocked != nil)
        t.catalyst = true
        precondition(t.blocked == nil)
        if r.inputs.count > 1 { t.offset = 60; precondition(t.blocked != nil) }
        let bounce = Collision(t,ar:false)
        if t.blocked != nil { precondition(bounce.frame(1) == bounce.start) }
        t.offset = 0
        t.energy = 100
        for n in 0...6 {
            for m in 0...(r.inputs.count == 1 ? 0 : 6) {
                t.stock = r.inputs.count == 1 ? [n] : [n,m]
                let table = ReactionTable(t)
                precondition((t.blocked == nil) == (t.batches > 0))
                precondition(zip(t.excess,r.inputs).contains { $0 < $1.number })
                precondition(table.before.sites.count <= Bench.limit)
                precondition(table.before.sites.mapValues(\.element) == table.after.sites.mapValues(\.element))
                precondition(table.sources.keys.sorted() == table.destinations.keys.sorted())
                precondition(table.after.sites.keys.allSatisfy { table.after.free($0) == 0 })
                precondition(table.before.parts.count == n+m)
                let expected = zip(r.inputs,t.excess).flatMap { Array(repeating:$0.molecule.name,count:$1) }
                    + r.outputs.flatMap { Array(repeating:$0.molecule.name,count:$0.number*t.batches) }
                let found = table.after.parts.map { table.after.label($0,catalog) }
                precondition(found.sorted() == expected.sorted(),"\(r.id) \(t.stock) \(found)")
                let ar = Collision(t,ar:true)
                precondition(ar.frame(0) == ar.start)
                precondition(ar.frame(1) == (t.batches == 0 ? ar.start : ar.finish))
                for f: Float in [0,0.25,0.4,0.6,0.85,1] {
                    let frame = ar.frame(f)
                    for (id,p) in frame {
                        precondition(p.x.isFinite && p.y.isFinite && p.z.isFinite)
                        precondition(p.y >= table.before.sites[id]!.atom.radius-0.0001)
                    }
                }
                trials += 1
            }
        }
    }
    precondition(Experiment.all[0].energy == -498 && Experiment.all[1].energy == 498)
    var t = Trial(Experiment.all[0])
    t.stock = [5,2]
    precondition(t.limiter == "O₂ limits yield" && t.batches == 2 && t.excess == [1,0])
    print("Phase 6 passed \(trials) stock combinations, atom IDs, products, limits, equation checks, activation, rebound and AR heights.")
}
checkDiscovery()
checkReactions()

func checkPuzzles() {
    var progress = PuzzleProgress()
    let rounds = Puzzle.rounds
    precondition(Set(rounds.map(\.id)).count == rounds.count)
    for (idx,round) in rounds.enumerated() {
        progress.index = idx
        var graph = round.start
        progress.check(graph)
        precondition(!round.matches(graph) && round.accepts(graph))
        precondition(!round.hint(for:graph).isEmpty)
        if round.isRepair {
            precondition(round.source!.formula == round.target.formula)
            let wrong = round.choices.first { $0 != round.answer }!
            progress.classify(wrong,in:graph)
            precondition(!progress.classified && progress.wrong == nil)
            var missing = graph
            missing.remove([0])
            precondition(!round.accepts(missing))
            // Even a same-formula model must use the original atom IDs.
            var replaced = graph
            replaced.remove([0])
            replaced.insert(graph.sites[0]!.element,at:.zero)
            precondition(!round.accepts(replaced))
            for edge in graph.edges {
                graph.cutForPuzzle(edge)
                precondition(round.accepts(graph) && !round.matches(graph))
            }
        } else {
            for id in round.target.model.sites.keys.sorted().reversed() {
                let atom = round.target.model.sites[id]!
                precondition(round.remaining(atom.element,in:graph) > 0)
                graph.insert(atom.element,at:atom.p)
                precondition(round.accepts(graph) && !round.matches(graph))
            }
            var extra = graph
            extra.insert("H",at:.zero)
            precondition(!round.accepts(extra))
        }
        var pool = Dictionary(grouping:graph.sites.keys.sorted()) { graph.sites[$0]!.element }
        var map = [Int:Int]()
        for i in round.target.model.sites.keys.sorted() {
            map[i] = pool[round.target.model.sites[i]!.element]!.removeLast()
        }
        var undo = Timeline()
        for edge in round.target.model.edges.reversed() {
            undo.save(graph)
            precondition(graph.attach(map[edge.b]!,map[edge.a]!,order:edge.order))
        }
        precondition(round.matches(graph))
        let q = simd_quatf(angle:2,axis:[0,1,0])
        graph.rotate(graph.focus,q)
        precondition(round.matches(graph))
        var wrongOrder = graph
        let b = wrongOrder.edges[0]
        wrongOrder.edges[0] = Bond(a:b.a,b:b.b,order:b.order == 2 ? 1 : 2)
        precondition(!round.matches(wrongOrder))
        graph = undo.travel(graph,redo:false)
        precondition(!round.matches(graph))
        graph = undo.travel(graph,redo:true)
        progress.check(graph)
        if let answer = round.answer {
            precondition(!progress.solved.contains(round.id))
            let wrong = round.choices.first { $0 != answer }!
            progress.classify(wrong,in:graph)
            precondition(progress.wrong == wrong && !progress.solved.contains(round.id))
            progress.classify(answer,in:graph)
            precondition(progress.classified)
        }
        precondition(progress.solved.contains(round.id))
        progress.check(round.start)
        precondition(!progress.classified && progress.solved.contains(round.id))
    }
    precondition(progress.next == nil && progress.solved.count == 15)
    // A four-edit repair of dimethyl ether to ethanol, without any new atoms.
    let first = rounds.first { $0.isRepair }!
    var g = first.start
    let hydrogen = g.neighbors(0).first { g.sites[$0]!.element == "H" }!
    g.cutForPuzzle(g.edge(1,2)!)
    g.cutForPuzzle(g.edge(0,hydrogen)!)
    precondition(g.attach(0,2,order:1) && g.attach(1,hydrogen,order:1))
    precondition(first.matches(g))
    print("Puzzles passed all 15 levels, 6 classification gates, cut/rejoin, fixed atoms, order, rotation, undo and replay.")
}
checkPuzzles()

func checkFinish() {
    var methane = Bench()
    methane.insert("C",at:.zero)
    precondition(methane.fill())
    let body = LiveBody(methane,ar:false)
    body.bloom(1)
    var peak:Float = 0
    for f in 0..<90 { body.advance(1.0/60); if f < 30 { peak = max(peak,body.unrest) } }
    precondition(peak > 0.1 && peak < 0.8 && body.unrest < 0.25,"\(peak) \(body.unrest)")
    // Near joins stay quick. Far ones never leap across the bench in a frame.
    let bond = methane.edges[0], rest = PullDynamics.world(methane,ar:false)
    for gap:Float in [0.1,1,3,5] {
        var from = rest
        from[bond.b]! += [gap,0,0]
        let a = BondArrival(graph:methane,from:from,bond:bond,ar:false)
        precondition(a.duration >= 0.15 && a.duration <= 0.46 && (gap > 1 || a.duration < 0.16))
        var old = a.frame(0), t:Float = 0, leap:Float = 0
        while t < 0.5 { t += 1/60; let p = a.frame(t); leap = max(leap,simd_distance(p[bond.b]!,old[bond.b]!)); old = p }
        precondition(old == a.end && leap < 0.62,"\(gap) \(leap)")
    }
    // A pull may lift a tabletop model. Snapping must not make it hop.
    for m in catalog {
        var g = Bench()
        precondition(g.addModel(m,at:.zero))
        for b in g.edges {
            let pull = PullDynamics(g,edge:b,ar:true,path:.share)!
            for f in 0..<45 { pull.drive(min(1,Float(f)/40),along:[0.2,0.9,0.1]); pull.advance(1.0/60) }
            let before = pull.visible()
            precondition(pull.release() != nil)
            let after = pull.visible()
            for i in pull.ids { precondition(simd_distance(before[i]!,after[i]!) < 0.08,"\(m.name) \(simd_distance(before[i]!,after[i]!))") }
        }
    }
    print("Finish passed the solved ripple and paced arrivals.")
}
checkFinish()

/// Every molecule a set of atoms can make, found by trying all bond orders
/// between the heavy atoms and filling the rest with hydrogen.
func isomers(_ inventory:[String:Int]) -> [Bench] {
    let room = ["C":4,"N":3,"O":2]
    let heavy = ["C","N","O"].flatMap { Array(repeating:$0,count:inventory[$0] ?? 0) }
    let pairs = heavy.indices.flatMap { a in heavy.indices.filter { $0 > a }.map { (a,$0) } }
    var found = [Bench]()
    for code in 0..<Int(pow(4.0,Double(pairs.count))) {
        var used = [Int](repeating:0,count:heavy.count), rest = code, links = [(Int,Int,Int)]()
        for (a,b) in pairs {
            let order = rest%4
            rest /= 4
            if order > 0 { links.append((a,b,order)); used[a] += order; used[b] += order }
        }
        let open = heavy.indices.map { room[heavy[$0]]!-used[$0] }
        guard open.allSatisfy({ $0 >= 0 }),open.reduce(0,+) == inventory["H"] ?? 0 else { continue }
        var g = Bench()
        for e in heavy { g.insert(e,at:.zero) }
        for (a,b,order) in links { g.edges.append(Bond(a:a,b:b,order:order)) }
        guard g.fragment(0).count == heavy.count else { continue }
        for (i,n) in open.enumerated() {
            for _ in 0..<n { let h = g.insert("H",at:.zero)!; g.edges.append(Bond(a:i,b:h,order:1)) }
        }
        if !found.contains(where:{ $0.matches($0.sites.keys.sorted(),g) }) { found.append(g) }
    }
    return found
}

func checkWits() {
    // Each riddle, restated as a rule, must fit one molecule and no other.
    typealias Rule = (Bench)->Bool
    func ids(_ g:Bench,_ e:String) -> [Int] { g.sites.keys.filter { g.sites[$0]!.element == e }.sorted() }
    func touching(_ g:Bench,_ i:Int,_ e:String) -> [Int] { g.neighbors(i).filter { g.sites[$0]!.element == e } }
    func order(_ g:Bench,_ a:String,_ b:String) -> [Int] {
        g.edges.filter { Set([g.sites[$0.a]!.element,g.sites[$0.b]!.element]) == Set([a,b]) }.map(\.order)
    }
    func ends(_ g:Bench) -> [Int] { ids(g,"C").filter { touching(g,$0,"C").count == 1 } }
    let any:Rule = { _ in true }
    let rules:[String:Rule] = [
        "Build/Water":any, "Build/Methane":any, "Build/Ammonia":any,
        "Build/Carbon dioxide":{ !$0.edges.contains { $0.order == 1 } },
        "Build/Ethene":any, "Build/Ethyne":any, "Build/Methanol":any,
        "Build/Ethanol":{ g in ids(g,"O").allSatisfy { touching(g,$0,"H").count == 1 } },
        "Build/Acetic acid":{ g in order(g,"C","C").count == 1 && order(g,"C","O").contains(2) &&
            ids(g,"C").contains { touching(g,$0,"O").count == 2 } },
        "Dimethyl ether/Ethanol":{ g in ids(g,"O").allSatisfy { touching(g,$0,"C").count == 1 } },
        "Ethanol/Dimethyl ether":{ g in ids(g,"O").allSatisfy { touching(g,$0,"H").isEmpty } },
        "Propanal/Acetone":{ g in ends(g).count == 2 && ends(g).allSatisfy { touching(g,$0,"O").isEmpty && touching(g,$0,"H").count == 3 } },
        "Acetone/Propanal":{ g in ends(g).contains { i in g.neighbors(i).contains { g.sites[$0]!.element == "O" && g.edge(i,$0)!.order == 2 } } },
        "1-Propanol/Isopropyl alcohol":{ g in ids(g,"O").allSatisfy { o in touching(g,o,"H").count == 1 && touching(g,o,"C").allSatisfy { touching(g,$0,"C").count == 2 } } },
        "Acetic acid/Methyl formate":{ g in order(g,"C","C").isEmpty && g.edges.contains { $0.order == 2 } }
    ]
    let groups = ["alcohol","ether","ester","ketone","aldehyde","acid"]
    for round in Puzzle.rounds {
        guard let rule = rules[round.id] else { preconditionFailure("No rule for \(round.id)") }
        let fits = isomers(round.inventory).filter(rule)
        precondition(fits.count == 1 && round.target.model.matches(round.target.model.sites.keys.sorted(),fits[0]),"\(round.id) fits \(fits.count)")
        let text = round.riddle.lowercased()
        precondition(!text.isEmpty && text.count <= 130,"\(round.id) riddle length \(text.count)")
        precondition(!text.contains(round.target.name.lowercased()) && !groups.contains { text.split(whereSeparator:{ !$0.isLetter }).contains(Substring($0)) },"\(round.id) gives itself away")
        precondition(!round.clue.contains("target to see"),"a hidden card cannot be turned")
    }
    precondition(Set(Puzzle.rounds.map(\.riddle)).count == Puzzle.rounds.count)

    // Each level keeps its own record. Wins saved by the last version are See it.
    var p = PuzzleProgress(solved:["Build/Water"])
    precondition(p.level == .see && p.isSolved(0) && p.count == 1)
    p.level = .name
    precondition(!p.isSolved(0) && p.count == 0)
    let water = Puzzle.rounds[0].target.model
    p.check(water)
    precondition(p.isSolved(0) && p.count == 1 && p.next == 1)
    p.level = .riddle
    precondition(!p.isSolved(0))
    precondition(Set(PuzzleProgress.known).isSuperset(of:p.solved) && PuzzleProgress.known.count == Puzzle.rounds.count*Level.allCases.count)

    // The card.
    for level in Level.allCases {
        var card = Glance(level)
        precondition(card.showing == (level == .see || level == .glimpse))
        for _ in 0..<290 { card.advance(1.0/60) }
        precondition(card.showing == (level == .see || level == .glimpse),"\(level) hid early")
        for _ in 0..<20 { card.advance(1.0/60) }
        precondition(card.showing == (level == .see) && card.seconds == 0 && card.peeks == 0)
        card.peek()
        precondition(card.showing && card.peeks == (level == .see ? 0 : 1))
        card.peek()
        precondition(card.peeks <= 1,"a peek already open is not a second one")
        for _ in 0..<400 { card.advance(1.0/60) }
        precondition(card.showing == (level == .see))
    }

    // A finished molecule that is not the answer is named, never called broken.
    let repair = Puzzle.rounds.first { $0.id == "Ethanol/Dimethyl ether" }!, build = Puzzle.rounds.first { $0.id == "Build/Ethanol" }!
    precondition(build.rival(Compound.named("Dimethyl ether")!.model) == "Dimethyl ether")
    precondition(build.rival(build.target.model) == nil && build.rival(Bench()) == nil)
    precondition(repair.rival(repair.start) == "Ethanol")
    var open = build.target.model
    open.remove([open.sites.keys.max()!])
    precondition(build.rival(open) == nil)
    let odd = isomers(["C":2,"H":4,"O":2]).first { g in Compound.library.allSatisfy { !g.matches(g.sites.keys.sorted(),$0.model) } }!
    precondition(Puzzle.rounds.first { $0.id == "Build/Acetic acid" }!.rival(odd) == "")

    // Forming a bond is always the stronger feeling.
    for order in 1...3 {
        for energy in [146,347,467,614,745,945] { precondition(Feel.form(order,energy) > Feel.rupture(energy)+0.2) }
    }
    func loudness(_ t:Tone) -> Float { let s = t.samples(44100); return s.map { $0*$0 }.reduce(0,+)/Float(s.count) }
    precondition(loudness(.rupture) < loudness(.single) && Tone.rupture.seconds > 0.4)

    // Idle frames are skipped, but no time is lost and a touch is never late.
    var pace = Pace(), total = 0.0, steps = 0
    for _ in 0..<600 { if let dt = pace.step(1.0/60,busy:false) { total += dt; steps += 1 } }
    precondition(steps <= 340 && abs(total-10) < 0.05,"\(steps) \(total)")
    precondition((0..<60).allSatisfy { _ in pace.step(1.0/60,busy:true) != nil })
    print("Wits passed \(rules.count) single-answer riddles, separate records, card timing, near misses, touch strength and idle pacing.")
}
checkWits()

func checkStory() {
    let beats = Story.chapter
    let troubles = beats.compactMap { beat -> Trouble? in if case .trouble(let t) = beat { return t }; return nil }
    precondition(troubles.map(\.want.name) == ["Acetone","Ethanol","Ethene"])
    precondition(troubles.map(\.from.name) == ["Isopropyl alcohol","Dimethyl ether","Ethanol"])
    // What he makes in one scene is what he has in the next.
    precondition(troubles[1].want.name == troubles[2].from.name)
    if case .page = beats.first!,case .page = beats.last! {} else { preconditionFailure("starts and ends on a page") }

    func atom(_ g:Bench,_ e:String,_ test:(Int)->Bool = { _ in true }) -> Int { g.sites.keys.sorted().first { g.sites[$0]!.element == e && test($0) }! }
    func hydrogen(_ g:Bench,on i:Int) -> Int { g.neighbors(i).first { g.sites[$0]!.element == "H" }! }
    for (n,t) in troubles.enumerated() {
        var g = t.start
        precondition(t.accepts(g) && !t.solved(g) && t.room(g) == 0 && g.selected == nil)
        precondition(!t.hints.isEmpty && !t.status(g).isEmpty)
        let o = atom(g,"O")
        switch n {
        case 0:
            let c = g.neighbors(o).first { g.sites[$0]!.element == "C" }!
            let a = hydrogen(g,on:o), b = hydrogen(g,on:c)
            g.cutForPuzzle(g.edge(o,a)!)
            precondition(!t.solved(g) && t.accepts(g) && t.room(g)! == -467 && t.status(g).contains("open"))
            g.cutForPuzzle(g.edge(c,b)!)
            precondition(g.attach(c,o,order:2))
            // The target is there, but two loose hydrogens are not finished.
            precondition(!t.solved(g) && t.status(g).contains("2"))
            precondition(g.attach(a,b,order:1))
        case 1:
            let ends = g.neighbors(o), h = hydrogen(g,on:ends[0])
            g.cutForPuzzle(g.edge(o,ends[1])!)
            g.cutForPuzzle(g.edge(ends[0],h)!)
            precondition(g.attach(ends[0],ends[1],order:1) && g.attach(o,h,order:1))
        default:
            // A wrong turn first: ethanal and hydrogen are real, but no help.
            var wrong = g
            let c = g.neighbors(o).first { g.sites[$0]!.element == "C" }!, a = hydrogen(g,on:o), b = hydrogen(g,on:c)
            wrong.cutForPuzzle(wrong.edge(o,a)!)
            wrong.cutForPuzzle(wrong.edge(c,b)!)
            precondition(wrong.attach(c,o,order:2) && wrong.attach(a,b,order:1))
            precondition(!t.solved(wrong) && t.status(wrong) == t.flops["Ethanal"]!)
            let far = g.neighbors(c).first { g.sites[$0]!.element == "C" }!, h = hydrogen(g,on:far)
            g.cutForPuzzle(g.edge(c,o)!)
            g.cutForPuzzle(g.edge(far,h)!)
            precondition(g.attach(c,far,order:2) && g.attach(o,h,order:1))
        }
        precondition(t.solved(g),"\(t.want.name)")
        // The page that follows says the room is cold or warm. It has to be.
        precondition((t.room(g)! < 0) == t.chills && abs(t.room(g)!) > 20,"\(t.want.name) \(t.room(g)!)")
        var short = g
        short.remove([short.sites.keys.max()!])
        precondition(!t.accepts(short) && !t.solved(short))
        for name in t.flops.keys { precondition(Compound.named(name) != nil,name) }
    }

    var p = StoryProgress()
    precondition(p.trouble == nil && p.page != nil)
    var pages = 0, scenes = 0
    while !p.finished {
        if let t = p.trouble { scenes += 1; precondition(!p.advance() && !t.ask.isEmpty); p.won = true; precondition(p.advance()) }
        else { pages += 1; precondition(p.advance()) }
    }
    precondition(scenes == 3 && pages == beats.count-3-1 && p.page != nil)
    precondition(StoryProgress(beat:999).beat == 0 && StoryProgress(beat:-1).beat == 0)
    for case .page(let page) in beats {
        precondition(!(page.caption+page.line).isEmpty && page.caption.count < 120 && page.line.count < 130,page.caption)
        for mark in page.art.marks { precondition(!Pen.steps(mark.d).isEmpty,"bad path \(mark.d.prefix(40))") }
    }
    print("Story passed \(scenes) solvable scenes, unfinished leftovers, a wrong turn, hot and cold, and \(pages+1) pages.")
}
func checkNotebook() {
    func first(_ s:String) -> String { Notebook.find(s).first?.name ?? "-" }
    let asks = ["acetone":"Acetone","Nail polish remover":"Acetone","rubbing alcohol":"Isopropyl alcohol","isopropanol":"Isopropyl alcohol",
                "  VINEGAR ":"Acetic acid","h2o":"Water","CO2":"Carbon dioxide","CH3CH2OH":"Ethanol","C₂H₆O":"Ethanol","CH3OCH3":"Dimethyl ether",
                "propan-2-one":"Acetone","ethylene":"Ethene","hand sanitizer":"Ethanol","acetne":"Acetone","isoproponal":"Isopropyl alcohol","C3H8":"Propane","nh3":"Ammonia"]
    for (q,want) in asks { precondition(first(q) == want,"\(q) gave \(first(q))") }
    precondition(Set(Notebook.find("C3H8O").map(\.name)) == ["1-Propanol","Isopropyl alcohol","Ethyl methyl ether"])
    precondition(Notebook.find("").count == Compound.library.count && Notebook.find("xyzzyx").isEmpty && Notebook.find("C99").isEmpty)
    // Every molecule in it can be walked through one atom at a time.
    for c in Compound.library {
        let s = Structure(guide:c)
        precondition(s.atoms.count == c.model.sites.count && s.bonds.count == c.model.edges.count)
        for n in 1..<s.atoms.count {
            let step = s.bonds.filter { $0.b == n }
            precondition(step.count == 1 && step[0].a < n && step[0].energy(s) != nil,"\(c.name) step \(n)")
            precondition(!s.step(n).isEmpty)
        }
        var g = Bench()
        precondition(g.addModel(s,at:.zero) && g.matches(g.focus,c.model),c.name)
    }
    print("Notebook passed \(asks.count) searches and \(Compound.library.count) step-by-step guides.")
}
checkStory()
checkNotebook()

func checkShop() {
    precondition(Shop.orders.count == 5 && Set(Shop.orders.map(\.want.name)).count == 5)
    func mass(_ c:Compound) -> Int { Shop.mass(c.model,c.model.focus) }
    precondition(mass(Compound.named("Water")!) == 18 && mass(Compound.named("Acetone")!) == 58 && mass(Compound.named("Carbon dioxide")!) == 44)
    // Every order, with what a good solution leaves over. Atoms must balance.
    let answers:[String:[(String,[String:Int])]] = [
        "Acetone":[("Rubbing alcohol",["Acetone":1,"Hydrogen":1]),("Glycerin",["Acetone":1,"Hydrogen peroxide":1])],
        "Carbon dioxide":[("Vinegar",["Carbon dioxide":1,"Methane":1])],
        "Water":[("Peroxide, two of them",["Water":2,"Oxygen":1]),("Hand sanitizer",["Water":1,"Ethene":1])],
        "Ethene":[("Camping gas",["Ethene":1,"Methane":1]),("Hand sanitizer",["Ethene":1,"Water":1])],
        "Acetic acid":[("Wine and air",["Acetic acid":1,"Water":1]),("Glycerin",["Acetic acid":1,"Methanol":1])]
    ]
    for order in Shop.orders {
        precondition(order.shelf.count == 3 && Set(order.shelf.map(\.label)).count == 3)
        let good = answers[order.want.name]!
        var best = 0.0
        for (label,parts) in good {
            let stock = order.shelf.first { $0.label == label }!
            var made = [String:Int]()
            for (name,n) in parts { for (e,k) in Puzzle.counts(Compound.named(name)!.model) { made[e,default:0] += k*n } }
            precondition(made == Puzzle.counts(stock.start),"\(order.want.name) from \(label) does not balance")
            precondition(stock.couldMake(order.want))
            best = max(best,Double(mass(order.want)*parts[order.want.name]!)/Double(Shop.mass(stock.start,Array(stock.start.sites.keys))))
        }
        precondition(abs(order.best-best) < 0.01,"\(order.want.name) best \(best)")
        // Exactly one shelf item is a dead end, and it is missing atoms.
        let dead = order.shelf.filter { s in !good.contains { $0.0 == s.label } }
        precondition(dead.count == 3-good.count && dead.allSatisfy { !$0.couldMake(order.want) },order.want.name)
        for stock in order.shelf {
            let g = stock.start
            precondition(g.parts.count == stock.parts.count && g.selected == nil && stock.accepts(g))
            let ids = g.sites.keys.sorted()
            for i in ids { for j in ids where i < j && !g.fragment(i).contains(j) { precondition(simd_distance(g.sites[i]!.p,g.sites[j]!.p) > 1.4,"\(stock.label) overlaps") } }
        }
        for name in order.flops.keys { precondition(Compound.named(name) != nil,name) }
        for text in [order.need,order.thanks,order.clue]+order.flops.values { precondition(!text.isEmpty && text.count < 125,text) }
        let given = order.need.lowercased()
        precondition(!given.contains(order.want.name.lowercased()),"an order never names the molecule")
        precondition(order.reaction(to:order.want.name) == order.thanks && order.reaction(to:"Glycerol") != order.thanks && !order.reaction(to:"C₂H₄O").isEmpty)
    }

    // Doubling: nothing to see for most of it, then it fills.
    var fill = Filling(moles:1.36)
    precondition(abs(fill.full-79.4) < 0.2 && fill.level < 1e-20 && fill.text == "1")
    var time = 0.0, unseen = 0.0, window = 0.0
    while fill.level < 1.05 && time < 30 { fill.pour(1.0/60); time += 1.0/60; if fill.level < 0.02 { unseen += 1.0/60 }; if abs(fill.level-1) <= 0.05 { window += 1.0/60 } }
    precondition(time > 6 && time < 14 && unseen > 3 && window > 0.18,"\(time) \(unseen) \(window)")
    for _ in 0..<600 { fill.pour(1.0/60) }
    precondition(fill.spilled && fill.level <= 1.26)
    var small = Filling(moles:1)
    while small.doublings < 10 { small.pour(0.01) }
    precondition(small.text.hasPrefix("1,0") && Filling.words(3.2e24) == "3.2 × 10²⁴",small.text)

    // A whole shift.
    var shop = ShopProgress()
    precondition(shop.stage == .front && !shop.takeStock(0))
    for (n,order) in Shop.orders.enumerated() {
        precondition(shop.order.want.name == order.want.name)
        shop.takeOrder()
        precondition(shop.stage == .shelf && shop.takeStock(0) && shop.stage == .bench)
        shop.wait(30)
        let used = n == 1 ? 0.0 : order.best
        precondition(shop.bottle(n == 1 ? "Methane" : order.want.name,share:used) && shop.stage == .fill)
        shop.serve(level:n == 2 ? 0.5 : 1.02)
        precondition(shop.stage == .served)
        let s = shop.score!
        precondition(s.right == (n != 1) && s.wait == 100 && (n == 2 ? s.fill < 40 : s.fill == 100))
        precondition(n == 1 ? s.tip == 0 : s.tip > 0,"\(s)")
        if n != 1 { precondition(s.atoms == 100) }
        shop.next()
    }
    precondition(shop.stage == .closed && shop.tips > 12 && shop.tips < 25 && shop.served == 4)
    var slow = ShopProgress()
    slow.takeOrder(); slow.wait(400); _ = slow.takeStock(0); _ = slow.bottle("Acetone",share:0.5); slow.serve(level:3)
    precondition(slow.score!.wait == 40 && slow.score!.fill == 30 && slow.score!.atoms < 60 && slow.score!.tip < 4)
    print("Shop passed 5 orders, \(Shop.orders.flatMap(\.shelf).count) shelf items, balanced atoms, doubling, scoring and a full shift.")
}
checkShop()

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

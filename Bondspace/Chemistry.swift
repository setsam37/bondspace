import Foundation

struct Atom: Decodable {
    let e: String
    let x, y, z: Float
    var position: SIMD3<Float> { [x,y,z] }
    var title: String { ["C":"Carbon", "H":"Hydrogen", "N":"Nitrogen", "O":"Oxygen"][e] ?? e }
    var radius: Float { e == "H" ? 0.35 : e == "C" ? 0.52 : 0.47 }
}

struct Bond: Decodable {
    let a, b, order: Int
    func key(_ m: Structure) -> String {
        m.atoms[a].e + (order == 2 ? "=" : "–") + m.atoms[b].e
    }
    // Representative gas-phase bond energies (kJ/mol), only for the guided targets.
    // These are neither a formation enthalpy nor a reaction pathway.
    func energy(_ m: Structure) -> Int? {
        ["C–C":347, "C=C":614, "C–O":358, "C=O":745, "C–H":413, "O–H":467][key(m)]
    }
}

struct Structure: Decodable, Identifiable {
    let id: Int
    let name, source, formula, fact: String
    let atoms: [Atom]
    let bonds: [Bond]
    var diameter: Float {
        atoms.map { a in
            2 * (sqrt(a.x*a.x + a.y*a.y + a.z*a.z) + a.radius)
        }.max() ?? 1
    }
    static let samples = [0,1,2,3,4]
    static let builds = [0,5,6,7,8]
    static func decode(_ data: Data) throws -> [Structure] {
        try JSONDecoder().decode([Structure].self, from: data)
    }
    static func matches(_ label: String) -> [Int] {
        let words = " " + label.lowercased().components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { !$0.isEmpty }.joined(separator: " ") + " "
        let synonyms = [["vinegar", "acetic acid", "ethanoic acid"], ["lemon", "lemons", "citric acid"],
                        ["water", "h2o"], ["baking soda","bicarbonate","sodium hydrogen carbonate"],
                        ["coffee","espresso","caffeine"]]
        return samples.filter { i in synonyms[i].contains { words.contains(" " + $0 + " ") } }
    }
}

struct Reaction {
    var acid = 3
    var bicarbonate = 2
    var yieldCount: Int { min(acid,bicarbonate) }
    var remainder: String {
        let d = abs(acid - bicarbonate)
        if d == 0 { return "Both reactants run out." }
        return acid > bicarbonate ? "\(d) acetic acid left over." : "\(d) bicarbonate left over."
    }
}

/// Model-space geometry only. The next atom, particles and shadows must never
/// prop the molecule up. Bonds are narrower than both endpoint spheres.
struct ContactSphere {
    let center: SIMD3<Float>
    let radius: Float

    static func lift(_ atoms: [ContactSphere], up: SIMD3<Float>) -> Float {
        var lowest = Float.greatestFiniteMagnitude
        for atom in atoms {
            let p = atom.center
            let h = p.x * up.x + p.y * up.y + p.z * up.z
            lowest = min(lowest, h - atom.radius)
        }
        return atoms.isEmpty ? 0 : -lowest
    }
}

/// Nonlinear visual encoding of reference bond energies, not an energy calculation.
struct BurstProfile {
    let strength: Double
    init(_ energy: Int) {
        let x = min(1, max(0, Double(energy - 347) / (745 - 347)))
        strength = 0.30*x + 0.70*x*x
    }
    var rays: Int { 32 + Int((strength * 96).rounded()) }
    var reach: Double { 0.21 + 0.27 * strength }
    var duration: Double { 0.84 + 0.86 * strength }
    var waves: Int { strength > 0.8 ? 3 : strength > 0.4 ? 2 : 1 }
}

// MARK: - Editable molecular graph. Positions are in approximate angstroms.
import simd

typealias Point3 = SIMD3<Float>
struct Site {
    var element: String
    var p: Point3
    var negative = false
    static let capacity = ["C":4,"N":3,"O":2,"H":1,"F":1,"Cl":1,"S":2,"Br":1,"I":1]
    static let en: [String:Float] = ["C":2.55,"N":3.04,"O":3.44,"H":2.20,"F":3.98,"Cl":3.16,"S":2.58,"Br":2.96,"I":2.66]
    var valence: Int { (Self.capacity[element] ?? 0) - (negative ? 1 : 0) }
    var lonePairs: Int { (["O":2,"S":2,"N":1,"F":3,"Cl":3,"Br":3,"I":3][element] ?? 0) + (negative ? 1 : 0) }
    var chi: Float { Self.en[element] ?? 0 }
    var atom: Atom { Atom(e:element,x:p.x,y:p.y,z:p.z) }
}

extension Bond {
    func has(_ id:Int) -> Bool { a == id || b == id }
    func other(_ id:Int) -> Int { a == id ? b : a }
    var symbol:String { ["","–","=","≡"][order] }
    func reference(_ graph:Bench) -> Int? {
        guard let x = graph.sites[a], let y = graph.sites[b] else { return nil }
        let key = [x.element,y.element].sorted().joined(separator:symbol)
        return ["C–C":347,"C=C":614,"C≡C":839,"C–O":358,"C=O":745,"C–H":413,
                "H–O":467,"H–H":436,"N–N":163,"N=N":418,"N≡N":945,"O–O":146,"O=O":498,
                "C–N":305,"C=N":615,"C≡N":891,"H–N":391,"C–F":485,"C–Cl":339,"C–Br":276,
                "C–I":240,"C–S":272,"H–S":347,"F–H":565,"Cl–H":431][key]
    }
    func pullDistance(_ g:Bench) -> Float { 58 + Float(reference(g) ?? 350)*0.119 }
    static func potential(_ stretch:Double) -> Double { pow(1-exp(-3.6*stretch),2) }
}

struct Bench {
    var sites = [Int:Site]()
    var edges = [Bond]()
    var selected:Int?
    var grouped = false
    var next = 0
    static let limit = 64
    static var starter:Bench {
        var g = Bench()
        _ = g.insert("C",at:[-1.35,-0.25,0])
        _ = g.append("C",to:0,order:1)
        _ = g.append("O",to:1,order:1)
        g.recenter()
        return g
    }
    func neighbors(_ i:Int) -> [Int] { edges.filter{$0.has(i)}.map{$0.other(i)} }
    func free(_ i:Int) -> Int { (sites[i]?.valence ?? 0) - edges.filter{$0.has(i)}.reduce(0){$0+$1.order} }
    func edge(_ i:Int,_ j:Int) -> Bond? { edges.first{$0.has(i) && $0.other(i) == j} }
    func fragment(_ i:Int,excluding skip:Bond? = nil) -> [Int] {
        guard sites[i] != nil else { return [] }
        var visited:Set<Int> = [i], pending = [i]
        while let v = pending.popLast() {
            for b in edges where b.has(v) {
                if let skip, b.a == skip.a && b.b == skip.b { continue }
                if visited.insert(b.other(v)).inserted { pending.append(b.other(v)) }
            }
        }
        return visited.sorted()
    }
    var parts:[[Int]] {
        var left = Set(sites.keys), out = [[Int]]()
        while let i = left.min() {
            let ids = fragment(i)
            left.subtract(ids)
            out.append(ids)
        }
        return out
    }
    var focus:[Int] { selected.map{fragment($0)} ?? [] }
    func center(_ ids:[Int]) -> Point3 { ids.reduce(Point3.zero){$0 + sites[$1]!.p}/Float(max(1,ids.count)) }
    mutating func shift(_ ids:[Int],_ delta:Point3) { for i in ids { sites[i]!.p += delta } }
    mutating func recenter() {
        let ids = sites.keys.sorted()
        shift(ids,-center(ids))
    }
    mutating func move(_ ids:[Int],by d:Point3,avoid:Bool) -> Bool {
        let other = Set(sites.keys).subtracting(ids)
        if avoid {
            for i in ids {
                for j in other {
                    let v = sites[i]!.p - sites[j]!.p
                    let cutoff = sites[i]!.atom.radius + sites[j]!.atom.radius + 0.18
                    if simd_length(v+d) < min(cutoff,simd_length(v)) { return false }
                }
            }
        }
        shift(ids,d)
        return true
    }
    mutating func rotate(_ ids:[Int],_ q:simd_quatf) {
        let c = center(ids)
        for id in ids {
            let p = sites[id]!.p
            sites[id]!.p = c + q.act(p-c)
        }
    }
    @discardableResult mutating func insert(_ e:String,at p:Point3,negative:Bool = false) -> Int? {
        guard Site.capacity[e] != nil, sites.count < Self.limit else { return nil }
        let id = next
        next += 1
        sites[id] = Site(element:e,p:p,negative:negative)
        selected = id
        return id
    }
    static func length(_ x:String,_ y:String,_ order:Int) -> Float {
        let radii:[String:Float] = ["H":0.32,"C":0.77,"N":0.71,"O":0.66,"F":0.60,"Cl":1.02,"Br":1.2,"S":1.04,"I":1.39]
        if x == "H" && y == "H" { return 0.74 }
        return (radii[x] ?? 0.75) + (radii[y] ?? 0.75) - (order == 3 ? 0.32 : order == 2 ? 0.19 : 0)
    }
    func angleCos(_ i:Int) -> Float {
        let attached = edges.filter{$0.has(i)}
        if attached.contains(where:{$0.order == 3}) || attached.filter({$0.order == 2}).count == 2 { return -1 }
        if attached.contains(where:{$0.order == 2}) { return -0.5 }
        return sites[i]?.element == "O" ? -0.25 : -1/3
    }
    // Search a sphere for an unoccupied direction, then relax pair constraints.
    func direction(_ i:Int,additional:[Point3] = []) -> Point3 {
        let p = sites[i]!.p
        let dirs = neighbors(i).map{simd_normalize(sites[$0]!.p-p)} + additional
        if dirs.isEmpty { return simd_normalize(Point3(1,0.35,0.12)) }
        let target = angleCos(i)
        var best = Float.greatestFiniteMagnitude, result = Point3.zero
        for k in 0..<96 {
            let z = 1 - (Float(k)+0.5)/48, r = sqrt(1-z*z), t = 2.399963*Float(k)
            let v = Point3(r*cos(t),r*sin(t),z)
            var score:Float = abs(z)*0.028 - v.x*0.015
            for n in dirs {
                let error = simd_dot(n,v)-target
                score += error*error
            }
            for s in sites.values where simd_distance(s.p,p+v*1.3) < 0.84 { score += 2 }
            if score < best { best = score; result = v }
        }
        return result
    }
    mutating func relax(_ ids:[Int]) {
        var constraints = [(Int,Int,Float,Float)]()
        for i in ids {
            let ns = neighbors(i)
            for a in ns where a > i {
                constraints.append((i,a,Self.length(sites[i]!.element,sites[a]!.element,edge(i,a)!.order),0.48))
            }
            for a in ns {
                for b in ns where b > a {
                    let x = Self.length(sites[i]!.element,sites[a]!.element,edge(i,a)!.order)
                    let y = Self.length(sites[i]!.element,sites[b]!.element,edge(i,b)!.order)
                    constraints.append((a,b,sqrt(x*x+y*y-2*x*y*angleCos(i)),0.17))
                }
            }
        }
        var repel = [(Int,Int)]()
        for a in ids {
            let bonded = Set(neighbors(a))
            for b in ids where b > a && !bonded.contains(b) { repel.append((a,b)) }
        }
        let index = Dictionary(uniqueKeysWithValues:ids.enumerated().map{($0.element,$0.offset)})
        let local = constraints.map{(index[$0.0]!,index[$0.1]!,$0.2,$0.3)}
        let apart = repel.map{(index[$0.0]!,index[$0.1]!)}
        var coords = ids.map{sites[$0]!.p}
        for _ in 0..<32 {
            for (i,j,length,weight) in local {
                let d = coords[j]-coords[i]
                let n = simd_length(d)
                let dp = n > 0.0001 ? d*((n-length)*weight/n) : Point3(0.12,0,0)
                coords[i] += dp
                coords[j] -= dp
            }
            for (i,j) in apart {
                let d = coords[j]-coords[i]
                let n = simd_length(d)
                if n < 1.35 {
                    let dp = n > 0.0001 ? d*((n-1.35)*0.23/n) : Point3(0,0.1,0.1)
                    coords[i] += dp
                    coords[j] -= dp
                }
            }
        }
        for (i,id) in ids.enumerated() { sites[id]!.p = coords[i] }
    }
    @discardableResult mutating func attach(_ i:Int,_ j:Int,order:Int) -> Bool {
        guard i != j, sites[i] != nil, sites[j] != nil, (1...3).contains(order) else { return false }
        let old = edge(i,j)?.order ?? 0
        guard free(i)+old >= order, free(j)+old >= order, order != old else { return false }
        edges.removeAll{$0.has(i) && $0.has(j)}
        edges.append(Bond(a:i,b:j,order:order))
        selected = j
        relax(fragment(i))
        return true
    }
    @discardableResult mutating func append(_ e:String,to i:Int,order:Int) -> Bool {
        guard (1...3).contains(order), free(i) >= order, (Site.capacity[e] ?? 0) >= order else { return false }
        let p = sites[i]!.p + direction(i)*Self.length(sites[i]!.element,e,order)
        guard let j = insert(e,at:p) else { return false }
        return attach(i,j,order:order)
    }
    mutating func fill() -> Bool {
        let ids = focus, old = selected
        let n = ids.reduce(0){ $0 + free($1) }
        guard n > 0, n + sites.count <= Self.limit else { return false }
        for i in ids {
            for _ in 0..<free(i) {
                let p = sites[i]!.p + direction(i)*Self.length(sites[i]!.element,"H",1)
                let j = insert("H",at:p)!
                edges.append(Bond(a:i,b:j,order:1))
            }
        }
        selected = old
        relax(focus)
        return true
    }
    mutating func remove(_ ids:[Int]) {
        for i in ids { sites.removeValue(forKey:i) }
        edges.removeAll{ids.contains($0.a) || ids.contains($0.b)}
        selected = sites.keys.min()
    }
    mutating func split(_ bond:Bond,by offset:Point3) {
        edges.removeAll{$0.has(bond.a) && $0.has(bond.b)}
        let side = fragment(bond.b)
        if !side.contains(bond.a) { shift(side,offset) }
        selected = bond.b
    }
    mutating func addModel(_ m:Structure,at p:Point3) -> Bool {
        guard sites.count + m.atoms.count <= Self.limit else { return false }
        let base = next
        for (i,a) in m.atoms.enumerated() {
            let charge = (m.id == 3 && i == 4) || (m.id == 10 && i == 3)
            insert(a.e,at:a.position+p,negative:charge)
        }
        for b in m.bonds { edges.append(Bond(a:base+b.a,b:base+b.b,order:b.order)) }
        selected = base
        return true
    }
    mutating func duplicate() -> Bool {
        let ids = focus
        guard !ids.isEmpty, sites.count+ids.count <= Self.limit else { return false }
        let delta = vacantSpot() - center(ids)
        var map = [Int:Int]()
        for i in ids {
            let s = sites[i]!
            map[i] = insert(s.element,at:s.p+delta,negative:s.negative)
        }
        let copy = edges.compactMap { b -> Bond? in
            guard let i = map[b.a], let j = map[b.b] else { return nil }
            return Bond(a:i,b:j,order:b.order)
        }
        edges += copy
        selected = map[ids[0]]
        return true
    }
    func vacantSpot() -> Point3 {
        let spots:[Point3] = [.zero,[3.7,0,0],[-3.7,0,0],[0,3.5,0],[0,-3.5,0],[3,3,0],[-3,3,0],[3,-3,0],[-3,-3,0]]
        return spots.first{p in sites.values.allSatisfy{simd_distance(p,$0.p)>2.25}} ?? [0,5,0]
    }
}

extension Bench {
    func formula(_ ids:[Int]) -> String {
        let elements = Dictionary(grouping:ids){sites[$0]!.element}
        let keys = elements.keys.sorted()
        let sequence = keys.contains("C") ? ["C","H"] + keys.filter{$0 != "C" && $0 != "H"} : keys
        let digits = Array("₀₁₂₃₄₅₆₇₈₉")
        let charge = ids.contains{sites[$0]!.negative} ? "⁻" : ""
        return sequence.compactMap{ e -> String? in
            guard let count = elements[e]?.count else { return nil }
            return e + (count < 2 ? "" : String(String(count).map{digits[$0.wholeNumberValue!]}))
        }.joined() + charge
    }
    func label(_ ids:[Int],_ catalog:[Structure]) -> String {
        if ids.isEmpty { return "Start a molecule" }
        if ids.count == 1 { return sites[ids[0]]!.atom.title }
        let open = ids.reduce(0){$0+free($1)}
        if let group = groupName(ids) { return group + " · 1 open" }
        if open > 0 { return "\(open) open bond" + (open == 1 ? "" : "s") }
        let f = formula(ids)
        let names = ["CH₄":"Methane","C₂H₆":"Ethane","C₂H₄":"Ethene","C₂H₂":"Ethyne",
                     "H₂O":"Water","H₃N":"Ammonia","CH₄O":"Methanol","CO₂":"Carbon dioxide",
                     "O₂":"Oxygen","N₂":"Nitrogen","H₂":"Hydrogen","H₂O₂":"Hydrogen peroxide",
                     "C₃H₈":"Propane","CH₂O":"Methanal"]
        if f == "C₂H₆O", let o = ids.first(where:{sites[$0]!.element == "O"}) {
            return neighbors(o).contains{sites[$0]!.element == "H"} ? "Ethanol" : "Dimethyl ether"
        }
        if let name = names[f] { return name }
        func linked(_ i:Int,_ e:String,_ n:Int = 1) -> [Int] {
            neighbors(i).filter{sites[$0]?.element == e && edge(i,$0)?.order == n}
        }
        let carbons = ids.filter{sites[$0]?.element == "C"}
        if f == "C₃H₆O" && carbons.contains(where:{linked($0,"O",2).count == 1 && linked($0,"C").count == 2}) { return "Acetone" }
        if f == "C₃H₈O₃" && carbons.allSatisfy({linked($0,"O").contains(where:{!linked($0,"H").isEmpty})}) { return "Glycerol" }
        if f == "C₄H₈O₂", let acyl = carbons.first(where:{!linked($0,"O",2).isEmpty}),
           let methyl = linked(acyl,"C").first, linked(methyl,"H").count == 3,
           let oxygen = linked(acyl,"O").first, linked(oxygen,"C").count == 2 { return "Ethyl acetate" }
        // Match the small bundled library by local connectivity, including bond order.
        func signature(_ g:Bench,_ list:[Int]) -> [String] {
            func key(_ i:Int,_ depth:Int) -> String {
                let e = g.sites[i]!.element
                if depth == 0 { return e }
                return e+"("+g.neighbors(i).map{g.edge(i,$0)!.symbol+key($0,depth-1)}.sorted().joined()+")"
            }
            return list.map{key($0,2)}.sorted()
        }
        let sig = signature(self,ids)
        for m in catalog where m.atoms.count == ids.count {
            var ref = Bench()
            _ = ref.addModel(m,at:.zero)
            if ref.formula(ref.focus) != f || signature(ref,ref.focus) != sig { continue }
            if m.id == 7 || m.id == 8, let b = edges.first(where:{$0.order == 2 && ids.contains($0.a)}) {
                let axis = simd_normalize(sites[b.b]!.p-sites[b.a]!.p)
                func side(_ i:Int) -> Point3 {
                    guard let k = neighbors(i).first(where:{!b.has($0) && sites[$0]!.element == "C"}) else { return .zero }
                    return simd_cross(axis,sites[k]!.p-sites[i]!.p)
                }
                return simd_dot(side(b.a),side(b.b)) > 0 ? "cis-But-2-ene" : "trans-But-2-ene"
            }
            return m.name
        }
        return "Custom structure"
    }
    func delocalized(_ b:Bond) -> Bool {
        for i in [b.a,b.b] where sites[i]?.element == "C" && sites[b.other(i)]?.element == "O" {
            let os = neighbors(i).filter{ sites[$0]?.element == "O" && neighbors($0).count == 1 }
            if os.contains(b.other(i)) && os.contains(where:{sites[$0]!.negative}) && os.contains(where:{edge(i,$0)?.order == 2}) { return true }
        }
        return false
    }
}

struct Timeline {
    var past = [Bench](), future = [Bench]()
    mutating func save(_ g:Bench) {
        past.append(g)
        if past.count > 60 { past.removeFirst() }
        future.removeAll()
    }
    mutating func travel(_ current:Bench,redo:Bool) -> Bench {
        if redo, let g = future.popLast() { past.append(current); return g }
        if !redo, let g = past.popLast() { future.append(current); return g }
        return current
    }
}

// MARK: - Magnetic placement
struct SnapSite {
    let id:Int
    let distance:Double
    let radius:Double
    let available:Int
    var gap:Double { max(0,distance-radius) }
}

struct Magnet {
    let target:Int?
    let blocked:Int?
    let strength:Double
    static func resolve(_ sites:[SnapSite],element:String,order:Int,locked:Int?) -> Magnet {
        let sorted = sites.sorted { a,b in
            let x = a.gap - (locked == a.id ? 9 : 0)
            let y = b.gap - (locked == b.id ? 9 : 0)
            return x == y ? a.distance < b.distance : x < y
        }
        let compatible = (Site.capacity[element] ?? 0) >= order && (1...3).contains(order)
        // Do not snap through the center of a full atom to one behind it.
        if let top = sites.min(by:{$0.distance < $1.distance}),
           top.distance < max(12,top.radius*0.80) {
            if compatible && top.available >= order { return Magnet(target:top.id,blocked:nil,strength:1) }
            return Magnet(target:nil,blocked:top.id,strength:0)
        }
        if compatible, let s = sorted.first(where:{$0.available >= order && $0.gap <= ($0.id == locked ? 62 : 50)}) {
            let t = min(1,max(0,(63-s.gap)/48))
            return Magnet(target:s.id,blocked:nil,strength:0.16+0.84*t*t*(3-2*t))
        }
        return Magnet(target:nil,blocked:sorted.first(where:{$0.gap < 8})?.id,strength:0)
    }
}

// MARK: - Local structure explorer
enum Family:String,CaseIterable {
    case acid = "Carboxylic acid", carboxylate = "Carboxylate", ester = "Ester", amide = "Amide"
    case aldehyde = "Aldehyde", ketone = "Ketone", alcohol = "Alcohol", ether = "Ether"
    case amine = "Amine", alkene = "Alkene", alkyne = "Alkyne", nitrile = "Nitrile"
    case thiol = "Thiol", halide = "Carbon–halogen bond"
    var motif:String {
        switch self {
        case .acid: return "–C(=O)–OH"
        case .carboxylate: return "–COO⁻"
        case .ester: return "–C(=O)–O–C"
        case .amide: return "–C(=O)–N"
        case .aldehyde: return "–CHO"
        case .ketone: return "C–C(=O)–C"
        case .alcohol: return "C–OH"
        case .ether: return "C–O–C"
        case .amine: return "C–N"
        case .alkene: return "C=C"
        case .alkyne: return "C≡C"
        case .nitrile: return "C≡N"
        case .thiol: return "C–SH"
        case .halide: return "C–X"
        }
    }
    var example:String {
        switch self {
        case .acid: return "This group can donate a proton. Acetic acid gives vinegar its acidity. Calcium propionate, a salt of propanoic acid, is a food preservative."
        case .carboxylate: return "This is the negatively charged form of a carboxylic acid group. Soap molecules have a charged carboxylate end that interacts with water and a long tail that associates with oils."
        case .ester: return "Some small esters have fruity scents. Ethyl acetate is an ester used as a solvent in coatings."
        case .amide: return "Repeating amide links hold nylon chains together. Hydrogen bonds between chains help give nylon fibers strength."
        case .aldehyde: return "Vanillin contains this terminal carbonyl group. The whole molecule contributes to the familiar smell of vanilla."
        case .ketone: return "A carbonyl sits between two carbons. Acetone is a small ketone used as a solvent in nail polish removers."
        case .alcohol: return "The O–H group can hydrogen-bond with water. In ethanol, that helps it mix with water and serve as a solvent in fragrances."
        case .ether: return "An oxygen bridges two carbons and can accept hydrogen bonds. Dimethyl ether is used as an aerosol propellant."
        case .amine: return "Many amines can accept a proton. Amine solutions are used to capture carbon dioxide from gas streams."
        case .alkene: return "The double bond restricts rotation. Ethene molecules can link into polyethylene, the plastic in many films and bags."
        case .alkyne: return "A triple bond creates a linear segment. Ethyne, also called acetylene, is a fuel used in welding."
        case .nitrile: return "This polar triple bond occurs in nitrile rubber, a material used in disposable gloves."
        case .thiol: return "Some small thiols have a strong smell. They are used as odorants to help people notice gas leaks."
        case .halide: return "The halogen matters. Carbon–fluorine bonds occur in PTFE coatings, while carbon–chlorine bonds occur in PVC pipes."
        }
    }
}

struct Insight {
    var counts = [Family:Int]()
    var open = 0
    var use:String?
    var combination:String?
    var completion:String?
    var families:[Family] { Family.allCases.filter{counts[$0] != nil} }
    mutating func add(_ f:Family) { counts[f,default:0] += 1 }
}

extension Bench {
    // Read the selected connected component. Never infer an application for an
    // arbitrary molecule solely because it contains a familiar substructure.
    func insight(_ ids:[Int],catalog:[Structure]) -> Insight {
        var report = Insight()
        guard !ids.isEmpty else { return report }
        func attached(_ i:Int,_ e:String,_ n:Int = 1) -> [Int] {
            neighbors(i).filter{sites[$0]?.element == e && edge(i,$0)?.order == n}
        }
        func saturatedCarbon(_ i:Int) -> Bool {
            sites[i]?.element == "C" && edges.filter{$0.has(i)}.allSatisfy{$0.order == 1}
        }
        func carbonyl(_ i:Int) -> Bool { sites[i]?.element == "C" && !attached(i,"O",2).isEmpty }
        for i in ids {
            guard let s = sites[i] else { continue }
            report.open += free(i)
            let c = attached(i,"C"), h = attached(i,"H")
            switch s.element {
            case "C":
                if carbonyl(i) {
                    let o = attached(i,"O")
                    if o.contains(where:{sites[$0]!.negative}) && !c.isEmpty { report.add(.carboxylate) }
                    else if o.contains(where:{!attached($0,"H").isEmpty}) && (!c.isEmpty || !h.isEmpty) { report.add(.acid) }
                    else if o.contains(where:{attached($0,"C").contains(where:{$0 != i && !carbonyl($0)})}) && (!c.isEmpty || !h.isEmpty) { report.add(.ester) }
                    else if !attached(i,"N").isEmpty && (!c.isEmpty || !h.isEmpty) { report.add(.amide) }
                    else if !h.isEmpty && c.count+h.count == 2 { report.add(.aldehyde) }
                    else if c.count == 2 { report.add(.ketone) }
                }
                for j in attached(i,"C",2) where j > i { report.add(.alkene) }
                for j in attached(i,"C",3) where j > i { report.add(.alkyne) }
                if !attached(i,"N",3).isEmpty { report.add(.nitrile) }
            case "O":
                if c.count == 1 && !h.isEmpty && saturatedCarbon(c[0]) { report.add(.alcohol) }
                if c.count == 2 && !c.contains(where:carbonyl) { report.add(.ether) }
            case "N":
                if !c.isEmpty && c.count+h.count == 3 && !c.contains(where:carbonyl) { report.add(.amine) }
            case "S":
                if !c.isEmpty && !h.isEmpty { report.add(.thiol) }
            case "Cl","Br","F","I": if !c.isEmpty { report.add(.halide) }
            default: break
            }
        }
        if report.counts[.acid] != nil && report.counts[.alcohol] != nil {
            report.combination = "A hydroxy acid has both an alcohol group and a carboxylic acid group. Lactic acid is one example. It is a building block for PLA, a plastic used in 3D printing."
        } else if report.counts[.acid] != nil && report.counts[.amine] != nil {
            report.combination = "An amine and a carboxylic acid appear together in amino acids such as glycine. These groups can form the peptide links in proteins."
        } else if (report.counts[.alcohol] ?? 0) > 1 {
            report.combination = "Several hydroxyl groups give water more places to hydrogen-bond. Glycerol has three and helps retain moisture in lotions."
        } else if report.counts[.amine] != nil && report.counts[.alcohol] != nil {
            report.combination = "Ethanolamine combines a water-friendly hydroxyl group with a basic amine. It is used in gas treatment to remove carbon dioxide."
        }
        if report.open > 0 {
            var possible = self
            possible.selected = ids.first
            if possible.fill() {
                let name = possible.label(possible.focus,catalog)
                if name != "Custom structure" {
                    report.completion = name + "  ·  " + possible.formula(possible.focus)
                }
            }
            return report
        }
        let name = label(ids,catalog)
        let known = [
            "Ethanol":"Ethanol is a solvent in fragrances. Its hydroxyl group interacts with water, while the carbon end helps it dissolve many scent molecules.",
            "Dimethyl ether":"Dimethyl ether is used as an aerosol propellant. It has the same formula as ethanol, but its oxygen sits between two carbons.",
            "Water":"Water is a solvent for many salts. Its polar molecules surround the separated ions.",
            "Acetic acid":"Acetic acid is the component that gives vinegar its acidity.",
            "Propanoic acid":"Propanoic acid is used to make propionate salts, including the food preservative calcium propionate.",
            "Citric acid":"Citric acid helps give beverages a tart taste. Its three acid groups can lose protons, and citrate can bind metal ions.",
            "Methane":"Methane is the main component of natural gas, a fuel for heating.",
            "Ethene":"Ethene is a starting material for polyethylene films and containers.",
            "Ethyne":"Ethyne is also called acetylene. It is used in welding.",
            "Carbon dioxide":"Carbon dioxide is the gas dissolved in sparkling water.",
            "Acetone":"Acetone is used to dissolve nail polish.",
            "Glycerol":"Glycerol helps lotions retain moisture through hydrogen bonding.",
            "Ethyl acetate":"Ethyl acetate is used as a solvent in paints and coatings."
        ]
        report.use = known[name]
        if let model = catalog.first(where:{$0.name == name}) {
            if model.id == 4 {
                // The simple conjugated-ring matcher cannot classify this fused system.
                report.counts = [:]
                report.combination = "Caffeine contains conjugated rings. The simple pattern matcher skips this ring system."
            }
            if report.use == nil && ![7,8].contains(model.id) { report.use = model.fact }
        }
        return report
    }
}

extension Bench {
    // Stage one addition without touching the user's edit history. The preview
    // and release share the exact same graph, including geometry relaxation.
    func staging(_ e:String,at i:Int,order:Int,ar:Bool,loose:Int? = nil,axis:Point3? = nil) -> Bench? {
        guard let old = sites[i],(1...3).contains(order),free(i) >= order,
              (Site.capacity[e] ?? 0) >= order else { return nil }
        let vector = axis ?? direction(i)
        guard simd_length(vector) > 0.001 else { return nil }
        let p = old.p + simd_normalize(vector)*Self.length(old.element,e,order)
        var next = self
        let added:Int
        if let loose {
            guard loose != i, sites[loose]?.element == e, free(loose) >= order, neighbors(loose).isEmpty else { return nil }
            added = loose
            next.sites[loose]!.p = p
        } else {
            guard let j = next.insert(e,at:p) else { return nil }
            added = j
        }
        next.edges.append(Bond(a:i,b:added,order:order))
        next.selected = added
        let ids = next.fragment(i)
        next.relax(ids)
        var shift = old.p-next.sites[i]!.p
        if ar {
            let oldCenter = center(fragment(i)), newCenter = next.center(ids)
            // Projection maps the model's center.y onto the tabletop's -z axis.
            shift.y = oldCenter.y-newCenter.y+oldCenter.z-newCenter.z-shift.z
        }
        next.shift(ids,shift)
        return next
    }
    func drawnPosition(_ i:Int,ar:Bool) -> Point3? {
        guard let p = sites[i]?.p else { return nil }
        guard ar else { return p }
        let ids = fragment(i), c = center(ids)
        let bottom = ids.map{sites[$0]!.p.y-sites[$0]!.atom.radius}.min() ?? 0
        return [p.x,p.y-bottom,p.z-c.z-c.y]
    }
}

// MARK: - Phase 3 • slow-motion molecular mechanics
// Distances use the sketch's angstrom scale. Time and force constants are
// chosen for visible, stable touch feedback. This is not an atomistic force field.
enum ElectronPath:String,CaseIterable {
    case share = "Split pair"
    case fixed = "Pair to anchor"
    case moving = "Pair to finger"
}

extension Site {
    var mass:Float {
        ["H":1.008,"C":12.011,"N":14.007,"O":15.999,"F":18.998,"S":32.06,
         "Cl":35.45,"Br":79.904,"I":126.9][element] ?? 12
    }
}

extension Bond {
    // Normalized derivative of the Morse-shaped potential used by PullPlot.
    static func resistance(_ x:Float) -> Float {
        let q = exp(-3.6*max(0,x))
        return 4*q*(1-q)
    }
}

final class PullDynamics {
    struct Spring {
        let i,j:Int
        let rest,k:Float
        let selected:Bool
    }
    struct Bend {
        let i,j,k:Int
        let cosine:Float
    }
    struct Contact {
        let i,j:Int
        let radius:Float
        let attraction:Float?
    }
    enum Phase { case dragging, returning, broken }
    let source:Bench
    let edge:Bond
    let ar:Bool
    let ids:[Int]
    let axis:Point3
    let energy:Int?
    let electronPath:ElectronPath?
    let original:[Int:Point3]
    private(set) var pos:[Int:Point3]
    private(set) var velocity:[Int:Point3]
    private(set) var target:[Int:Point3]
    private(set) var phase:Phase = .dragging
    private(set) var progress:Float = 0
    private(set) var age:Float = 0
    private(set) var time:Float = 0
    /// True once the bond has given way under the finger. Call release() next.
    private(set) var snapped = false
    private var strained:Float = 0
    private(set) var contacts = [Contact]()
    private(set) var springs = [Spring]()
    private var components:[[Int]]
    private var bends = [Bend]()
    private var mass = [Int:Float]()
    private var radius = [Int:Float]()
    var animateGrip = true
    private var carry:Double = 0
    private var direction:Point3
    private let step:Double = 1/180
    var done:Bool { phase != .dragging && age >= (phase == .returning ? 1.25 : 1.65) }

    init?(_ g:Bench,edge b:Bond,ar:Bool,path:ElectronPath) {
        guard let bond = g.edge(b.a,b.b),bond.order == b.order else { return nil }
        let start = Self.world(g,ar:ar)
        let d = start[b.b]! - start[b.a]!
        guard simd_length(d) > 0.001 else { return nil }
        source = g
        edge = b
        self.ar = ar
        axis = simd_normalize(d)
        direction = axis
        energy = b.reference(g)
        components = g.parts
        ids = g.sites.keys.sorted()
        let part = g.fragment(b.a)
        electronPath = b.order == 1 && !g.delocalized(b) && !part.contains(where:{ g.sites[$0]!.negative }) ? path : nil
        original = start
        pos = start
        target = start
        velocity = start.mapValues{_ in Point3.zero}
        for i in ids {
            mass[i] = g.sites[i]!.mass
            radius[i] = g.sites[i]!.atom.radius
        }
        configure(g)
    }
    static func world(_ g:Bench,ar:Bool) -> [Int:Point3] {
        if !ar { return g.sites.mapValues{$0.p} }
        var out = [Int:Point3]()
        for ids in g.parts {
            let c = g.center(ids)
            let low = ids.map{g.sites[$0]!.p.y - g.sites[$0]!.atom.radius}.min()!
            for i in ids {
                let p = g.sites[i]!.p
                out[i] = [p.x,p.y-low,p.z-c.z-c.y]
            }
        }
        return out
    }
    private func configure(_ g:Bench) {
        components = g.parts
        springs.removeAll()
        contacts.removeAll()
        bends.removeAll()
        for b in g.edges {
            let len = simd_distance(target[b.a]!,target[b.b]!)
            let k = 1800 + Float(b.reference(g) ?? 350)*4.6
            springs.append(Spring(i:b.a,j:b.b,rest:len,k:k,selected:b.has(edge.a) && b.has(edge.b)))
        }
        for j in ids {
            let ns = g.neighbors(j)
            for i in ns {
                for k in ns where i < k {
                    let a = target[i]! - target[j]!, b = target[k]! - target[j]!
                    let c = simd_dot(a,b)/max(0.0001,simd_length(a)*simd_length(b))
                    bends.append(Bend(i:i,j:j,k:k,cosine:c))
                }
            }
        }
        // Intermolecular soft contacts. Weak springs model initially aligned
        // hydrogen bonds and cease coupling when the donor moves too far away.
        for (index,left) in components.enumerated() {
            for right in components.dropFirst(index+1) {
                for i in left {
                    for j in right {
                        let d = simd_distance(target[i]!,target[j]!)
                        let h = g.sites[i]!.element == "H" ? i : j
                        let other = h == i ? j : i
                        var weak:Float?
                        let types = ["O","N","F"]
                        if g.sites[h]!.element == "H", types.contains(g.sites[other]!.element),
                           (1.35...2.55).contains(d), let donor = g.neighbors(h).first, types.contains(g.sites[donor]!.element) {
                            let x = target[h]!-target[donor]!, y = target[other]!-target[h]!
                            if simd_dot(x,y) > 0.68*simd_length(x)*d { weak = d }
                        }
                        contacts.append(Contact(i:i,j:j,radius:min(d,radius[i]!+radius[j]!+0.18),attraction:weak))
                    }
                }
            }
        }
    }
    func drive(_ fraction:Float,along v:Point3) {
        guard phase == .dragging else { return }
        progress = max(0,min(1,fraction))
        if simd_length(v) > 0.001 {
            let u = simd_normalize(v)
            let across = u - axis*simd_dot(u,axis)
            direction = simd_normalize(axis + 0.54*across)
        }
    }
    func advance(_ seconds:Double) {
        carry += min(0.067,max(0,seconds))
        while carry+1e-10 >= step {
            integrate(Float(step))
            carry -= step
        }
    }
    /// Continue from the pose already on screen.
    func adopt(_ points:[Int:Point3],_ speeds:[Int:Point3] = [:]) {
        for i in ids {
            if let p = points[i] { pos[i] = p }
            if let v = speeds[i] { velocity[i] = v }
        }
    }
    var stretch:Float { simd_distance(pos[edge.a]!,pos[edge.b]!)-simd_distance(original[edge.a]!,original[edge.b]!) }
    private func integrate(_ dt:Float) {
        time += dt
        if phase != .dragging { age += dt }
        else if progress >= 1 {
            // The bond lets go when its length runs away past the force peak.
            // A stiff ring may never stretch that far, so a held full pull
            // also breaks it after a moment.
            strained += dt
            if stretch > 1.05 || strained > 0.16 { snapped = true }
        } else { strained = 0 }
        var f = [Int:Point3](minimumCapacity:ids.count)
        for i in ids {
            // A soft support represents the stabilizing grip of the workbench.
            let w = mass[i]!
            let stiffness:Float = phase == .dragging ? 110 : (phase == .broken ? 112 : 170)
            let damping:Float = phase == .dragging ? 8 : 6.6
            f[i] = w*(stiffness*(target[i]!-pos[i]!) - damping*velocity[i]!)
        }
        for s in springs {
            let d = pos[s.j]! - pos[s.i]!
            let length = max(0.0001,simd_length(d)), unit = d/length
            let stretch = length - s.rest
            var k = s.k
            if s.selected && phase == .dragging {
                k *= 1/(1+2.8*max(0,stretch)*max(0,stretch))
            }
            let speed = simd_dot(velocity[s.j]!-velocity[s.i]!,unit)
            let force = unit*(k*stretch + 3.8*speed)
            f[s.i]! += force
            f[s.j]! -= force
        }
        // Gradient of a harmonic restraint on cos(theta). The three forces sum to zero.
        for b in bends {
            let a = pos[b.i]!-pos[b.j]!, c = pos[b.k]!-pos[b.j]!
            let u = max(0.15,simd_length(a)), v = max(0.15,simd_length(c))
            let x = a/u, y = c/v, cosine = simd_dot(x,y)
            let force:Float = -760*(cosine-b.cosine)
            let one = (y-x*cosine)*(force/u), two = (x-y*cosine)*(force/v)
            f[b.i]! += one
            f[b.k]! += two
            f[b.j]! -= one+two
        }
        for c in contacts {
            let d = pos[c.j]!-pos[c.i]!
            let r2 = simd_length_squared(d)
            if r2 > (c.attraction == nil ? c.radius*c.radius : 7.84) { continue }
            let r = max(0.001,sqrt(r2))
            let force = c.attraction.map{240*(r-$0)} ?? (2200*min(0,r-c.radius))
            let push = d*(force/r)
            f[c.i]! += push
            f[c.j]! -= push
        }
        if phase == .dragging {
            let i = edge.b
            // A very small oscillating drive keeps the coupled vibration
            // visible while the user holds a stretched bond in place.
            let ripple = animateGrip ? 0.046*sin(time*28) + 0.018*sin(time*43) : 0
            let aim = original[i]! + direction*((2.15+ripple)*progress)
            let force = (aim-pos[i]!)*1950 - velocity[i]!*68
            f[i]! += mass[i]!*force
        }
        for i in ids {
            var v = velocity[i]! + f[i]!*(dt/mass[i]!)
            let speed = simd_length(v)
            if speed > 32 { v *= 32/speed }
            velocity[i] = v
            pos[i]! += v*dt
        }
        // The harmonic approximation is poor at very small separations. Limit
        // compression at the rendered cores, distributing the constraint by
        // inverse mass and removing inward relative velocity at contact.
        for _ in 0..<3 {
            var adjusted = false
            for s in springs {
                let d = pos[s.j]!-pos[s.i]!
                let lower = min(s.rest*0.96,max(s.rest*0.80,radius[s.i]!+radius[s.j]!+0.025))
                if simd_length_squared(d) >= lower*lower { continue }
                adjusted = true
                let length = simd_length(d)
                let axis = length > 0.0001 ? d/length : self.axis
                let a = mass[s.j]!/(mass[s.i]!+mass[s.j]!)
                let b = 1-a
                let correction = axis*(lower-length)
                pos[s.i]! -= a*correction
                pos[s.j]! += b*correction
                let speed = simd_dot(velocity[s.j]!-velocity[s.i]!,axis)
                if speed < 0 {
                    let impulse = axis*(speed*1.12)
                    velocity[s.i]! += a*impulse
                    velocity[s.j]! -= b*impulse
                }
            }
            if !adjusted { break }
        }
    }
    func visible() -> [Int:Point3] {
        guard ar else { return pos }
        var points = pos
        for part in components {
            let bottom = part.map{pos[$0]!.y-radius[$0]!}.min() ?? 0
            for i in part { points[i]!.y -= phase == .broken ? BondArrival.settling(bottom) : bottom }
        }
        return points
    }
    func totalMass(_ ids:[Int]) -> Float { ids.reduce(0){$0+mass[$1]!} }
    // Returns an edit only on rupture. A gentle release leaves history intact.
    func release() -> Bench? {
        guard phase == .dragging else { return nil }
        if time < 0.05 { advance(0.055) }
        age = 0
        guard progress >= 1 else { phase = .returning; return nil }
        phase = .broken
        var result = source
        result.split(edge,by:.zero)
        let left = result.fragment(edge.a), right = result.fragment(edge.b)
        if !left.contains(edge.b) {
            let ma = totalMass(left), mb = totalMass(right)
            var vector = direction
            if ar {
                vector.y = 0
                vector = simd_length(vector) > 0.18 ? simd_normalize(vector) : Point3(1,0,0)
            }
            let distance:Float = 2.55
            for (part,offset,tip) in [(left,-mb/(ma+mb),edge.a),(right,ma/(ma+mb),edge.b)] {
                // Rotate about the fragment's mass center, keeping the center's
                // recoil inversely proportional to fragment mass.
                let m = totalMass(part)
                let center = part.reduce(Point3.zero){$0+original[$1]!*mass[$1]!}/m
                let torque = simd_cross(original[tip]!-center,vector)
                let direction = simd_length(torque) > 0.001 ? simd_normalize(torque) : Point3(0,1,0)
                let q = simd_quatf(angle:0.30*offset*min(1,simd_length(torque)),axis:direction)
                for i in part {
                    let final = center + q.act(original[i]!-center) + vector*(distance*offset)
                    result.sites[i]!.p = final
                    velocity[i]! += vector*(offset*10)
                }
                if ar {
                    let c = result.center(part)
                    result.shift(part,[0,-c.z-c.y,0])
                }
            }
            // The rendering coordinates for separate AR models have independent
            // centroids. Preserve the original local depth for subsequent edits.
            if ar {
                for part in [left,right] {
                    let c = result.center(part)
                    result.shift(part,[0,0,-c.z])
                }
            }
        }
        target = Self.world(result,ar:ar)
        configure(result)
        return result
    }
}

// MARK: - Direct manipulation
// A direction is a candidate bond axis, not an electron orbital. The local
// frame stays fixed for the duration of the drag, including a camera move.
extension Bench {
    func landingAxes(at i:Int, element:String, order:Int) -> [Point3] {
        guard let site = sites[i], (1...3).contains(order), free(i) >= order,
              (Site.capacity[element] ?? 0) >= order else { return [] }
        let ns = neighbors(i)
        let dirs = ns.compactMap { j -> Point3? in
            let v = sites[j]!.p-site.p
            return simd_length(v) > 0.0001 ? simd_normalize(v) : nil
        }
        let doubles = edges.filter{$0.has(i) && $0.order == 2}.count + (order == 2 ? 1 : 0)
        let linear = order == 3 || doubles >= 2 || edges.contains{$0.has(i) && $0.order == 3}
        let cosA:Float = linear ? -1 : doubles == 1 ? -0.5 : site.element == "O" ? -0.25 : -1/3
        let sinA = sqrt(max(0,1-cosA*cosA))
        let x = Point3(1,0,0), y = Point3(0,1,0), z = Point3(0,0,1)
        let count = min(free(i)-order+1, max(1,(linear ? 2 : doubles == 1 ? 3 : 4)-ns.count))
        if dirs.isEmpty {
            if count == 4 {
                let a:Float = sqrt(2/3 as Float), b:Float = sqrt(1/3 as Float)
                return [[a,0,b],[0,a,-b],[-a,0,b],[0,-a,-b]]
            }
            if count == 3 {
                let r = sqrt((2-2*cosA)/3), h = sqrt(max(0,1-r*r))
                return [Point3(0,r,h),Point3(0.8660254*r,-0.5*r,h),Point3(-0.8660254*r,-0.5*r,h)]
            }
            if count == 2 {
                let u = sqrt((1-cosA)/2), v = sqrt((1+cosA)/2)
                return [Point3(u,v,0),Point3(-u,v,0)]
            }
            return [x]
        }
        let a = dirs[0]
        if linear { return [-a] }
        if dirs.count == 1 {
            // Stagger around the existing axis to avoid head-on projections.
            let u = simd_normalize(simd_cross(a,abs(a.z) < 0.88 ? z : y))
            let v = simd_cross(a,u)
            var out = [Point3]()
            for k in 0..<count {
                let phase = (count == 3 ? 0.36 : 0) + 2*Float.pi*Float(k)/Float(count)
                let d = a*cosA + (u*cos(phase)+v*sin(phase))*sinA
                out.append(d)
            }
            return out
        }
        if dirs.count == 2 && count == 2 {
            let cross = simd_cross(dirs[0],dirs[1]), sum = dirs[0]+dirs[1]
            if simd_length(cross) > 0.01 && simd_length(sum) > 0.01 {
                let bisector = -simd_normalize(sum)
                let along = min(0.97,-2*cosA/simd_length(sum))
                let normal = simd_normalize(cross)*sqrt(1-along*along)
                return [along*bisector+normal,along*bisector-normal]
            }
        }
        let sum = dirs.reduce(Point3.zero,+)
        return simd_length(sum)>0.03 ? [-simd_normalize(sum)] : [direction(i)]
    }

    func distances(from i:Int) -> [Int:Int] {
        var levels = [i:0], queue = [i], index = 0
        while index < queue.count {
            let j = queue[index]
            index += 1
            for k in neighbors(j) where levels[k] == nil {
                levels[k] = (levels[j] ?? 0) + 1
                queue.append(k)
            }
        }
        return levels
    }
}

enum Docking {
    // Hysteresis in screen points; a central touch keeps its last choice.
    static func slot(_ scores:[Float], previous:Int?, centered:Bool) -> Int? {
        guard let best = scores.indices.min(by:{scores[$0]<scores[$1]}) else { return nil }
        if let old = previous, scores.indices.contains(old),
           centered || scores[old] < scores[best]+11 { return old }
        return best
    }
    static func ease(_ t:Float) -> Float {
        let u = min(1,max(0,t))
        return u*u*(3-2*u)
    }
    static func push(_ v:Point3, clearance:Float, fallback:Point3) -> Point3 {
        let r = simd_length(v)
        guard r < clearance else { return .zero }
        let normal = r > 0.001 ? v/r : fallback
        return normal*(clearance-r)
    }
    /// Magnetic acceleration: slow to start, fastest at contact.
    static func capture(_ t:Float) -> Float {
        let u = min(1,max(0,t))
        return u*u*(0.6+0.4*u)
    }
    static func arrival(_ t:Float) -> Float {
        if t <= 0 { return 0 }
        if t >= 0.46 { return 1 }
        // A short underdamped arrival, cut to exact rest after the tail.
        let a = 25*t
        return 1-exp(-18*t)*(cos(a)+0.72*sin(a))
    }
}

// Exact integration for a critically damped spring with a piecewise constant
// target. Frequency is independent of display refresh rate.
struct Drift {
    var value = Point3.zero
    var speed = Point3.zero
    mutating func follow(_ goal:Point3,dt:Float,frequency:Float) {
        let x = value-goal
        let c = speed+frequency*x
        let decay = exp(-frequency*dt)
        value = goal+(x+c*dt)*decay
        speed = (speed-c*frequency*dt)*decay
    }
}

// A commit or cancellation starts at the displayed pose. The graph is already
// final and can be edited again at any instant, even before the wave ends.
struct BondArrival {
    let start:[Int:Point3]
    let end:[Int:Point3]
    let newID:Int?
    let floorGroups:[[Int]]
    let radii:[Int:Float]
    init(graph:Bench,from:[Int:Point3],bond:Bond?,ar:Bool) {
        start = from
        end = PullDynamics.world(graph,ar:ar)
        newID = bond?.b
        floorGroups = ar ? graph.parts : []
        radii = graph.sites.mapValues{$0.atom.radius}
    }
    /// A new bond accelerates into place, then the live body takes over.
    var duration:Float { newID == nil ? 0.46 : 0.15 }
    func frame(_ t:Float) -> [Int:Point3] {
        if t <= 0 { return start }
        if t >= duration { return end }
        var positions = end
        for (i,p) in end {
            let u = newID == nil ? Docking.arrival(t) : Docking.capture(t/duration)
            let result = (start[i] ?? p)*(1-u) + p*u
            positions[i] = result
        }
        Self.ground(&positions,groups:floorGroups,radii:radii)
        return positions
    }
    /// Never sink into the table. A small gap closes at once, while a piece
    /// broken off high up keeps its height and falls as its spring brings it down.
    static func settling(_ gap:Float) -> Float { min(gap,0.06) }
    static func ground(_ points:inout [Int:Point3],groups:[[Int]],radii:[Int:Float],falling:Bool = false) {
        for group in groups {
            var bottom = Float.greatestFiniteMagnitude
            for i in group {
                if let p = points[i],let r = radii[i] { bottom = min(bottom,p.y-r) }
            }
            if bottom < Float.greatestFiniteMagnitude {
                for i in group { points[i]?.y -= falling ? settling(bottom) : bottom }
            }
        }
    }
}

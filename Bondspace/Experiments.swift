import Foundation
import simd

struct Reagent {
    let molecule: Compound
    let number: Int
    let symbol: String
    init(_ name: String, _ number: Int, _ formula: String? = nil) {
        guard let hit = Compound.named(name) else { preconditionFailure("Unknown species \(name)") }
        self.molecule = hit
        self.number = number
        self.symbol = formula ?? hit.formula
    }
    func term(_ count: Int) -> String { (count == 1 ? "" : "\(count)") + symbol }
    var elements: [String:Int] {
        Dictionary(grouping:molecule.model.sites.values,by:\.element).mapValues(\.count)
    }
    var bondSum: Int {
        let g = molecule.model
        return g.edges.reduce(0) { $0 + $1.reference(g)! }
    }
}

/// A net equation, not an elementary reaction. Only species whose bond
/// energies are available in the local table are used for these estimates.
struct Experiment: Identifiable {
    let id: String
    let inputs: [Reagent]
    let outputs: [Reagent]
    let lesson: String
    static let all = [
        Experiment(id:"Make water", inputs:[Reagent("Hydrogen",2),Reagent("Oxygen",1)],
                   outputs:[Reagent("Water",2)],
                   lesson:"Each oxygen molecule supplies two oxygen atoms. Pair it with two hydrogen molecules to make two waters."),
        Experiment(id:"Split water", inputs:[Reagent("Water",2)],
                   outputs:[Reagent("Hydrogen",2),Reagent("Oxygen",1)],
                   lesson:"Water splitting requires energy. Compare the sign of the energy change with Make water. A catalyst cannot supply that energy."),
        Experiment(id:"Make ammonia", inputs:[Reagent("Nitrogen",1),Reagent("Hydrogen",3)],
                   outputs:[Reagent("Ammonia",2,"NH₃")],
                   lesson:"One N₂ needs three H₂. The maximum yield assumes complete conversion. Actual ammonia synthesis is reversible."),
        Experiment(id:"Hydrogenate ethene", inputs:[Reagent("Ethene",1),Reagent("Hydrogen",1)],
                   outputs:[Reagent("Ethane",1)],
                   lesson:"The C=C bond becomes a single bond. Each carbon gains a hydrogen. Compare the carbon geometry in Sandbox.")
    ]
    var species: [Reagent] { inputs + outputs }
    var ratio: [Int] { species.map(\.number) }
    var energy: Int {
        inputs.reduce(0) { $0 + $1.number * $1.bondSum } - outputs.reduce(0) { $0 + $1.number * $1.bondSum }
    }
    func equation(_ coefficients: [Int]) -> String {
        let terms = zip(species,coefficients).map { $0.term($1) }
        return terms.prefix(inputs.count).joined(separator:" + ") + " → " + terms.dropFirst(inputs.count).joined(separator:" + ")
    }
    func totals(_ coefficients: [Int]) -> [(element:String, left:Int, right:Int)] {
        let elements = Set(species.flatMap { $0.elements.keys })
        return elements.sorted().map { e in
            var left = 0, right = 0
            for (i,r) in species.enumerated() {
                let n = (r.elements[e] ?? 0) * coefficients[i]
                if i < inputs.count { left += n } else { right += n }
            }
            return (e,left,right)
        }
    }
    func balanced(_ c: [Int]) -> Bool {
        c.count == species.count && c.allSatisfy { $0 > 0 } && totals(c).allSatisfy { $0.left == $0.right }
    }
}

struct Trial {
    let recipe: Experiment
    var stock: [Int]
    var coefficients: [Int]
    var energy = 60.0
    var catalyst = false
    var offset = 0.0

    init(_ recipe: Experiment) {
        self.recipe = recipe
        stock = recipe.inputs.map(\.number)
        coefficients = recipe.ratio
    }
    var batches: Int { zip(stock,recipe.inputs).map { $0 / $1.number }.min() ?? 0 }
    var excess: [Int] { zip(stock,recipe.inputs).map { $0 - batches * $1.number } }
    var products: String { recipe.outputs.map { $0.term($0.number*batches) }.joined(separator:" + ") }
    var remaining: String {
        let rest = zip(excess,recipe.inputs).compactMap { $0 > 0 ? $1.term($0) : nil }
        return rest.isEmpty ? "Nothing left over" : rest.joined(separator:" + ") + " left over"
    }
    var limiter: String {
        // Compare ratios before integer truncation, even for incomplete batches.
        let ratios = zip(stock,recipe.inputs).map { Double($0) / Double($1.number) }
        if ratios.count == 1 { return "\(batches) complete sets" }
        if ratios[0] == ratios[1] { return "Exact ratio" }
        return recipe.inputs[ratios[0] < ratios[1] ? 0 : 1].symbol + " limits yield"
    }
    // Unitless teaching controls. They deliberately do not encode rates,
    // measured barriers, or an actual orientation constraint for a net equation.
    var barrier: Double { (recipe.energy > 0 ? 85 : 55) - (catalyst ? 23 : 0) }
    var blocked: String? {
        if !recipe.balanced(coefficients) { return "Balance the equation first." }
        if batches == 0 { return "Add enough molecules for one complete set." }
        if recipe.inputs.count > 1 && abs(offset) > 25 { return "Glancing collision. Move the angle closer to 0°." }
        if energy < barrier { return "Below the barrier. Raise energy or try a catalyst." }
        return nil
    }
}

/// Reactant and product graphs share exactly the same site IDs. Each complete
/// set has its own atom pool. Unused molecules retain their existing bonds.
struct ReactionTable {
    let before: Bench
    let after: Bench
    let participants: Set<Int>
    let centers: [Int:Point3]
    let scale: Float
    let destinations: [Int:String]
    let sources: [Int:String]

    init(_ trial: Trial) {
        let recipe = trial.recipe
        let count = trial.stock.reduce(0,+)
        let productCount = trial.batches * recipe.outputs.reduce(0){$0+$1.number}
        let totalAfter = productCount + trial.excess.reduce(0,+)
        let largest = max(count,totalAfter)
        let pitch: Float = recipe.species.contains { $0.molecule.model.sites.count > 5 } ? 4.5 : 3.3
        scale = min(1.32, 9.7 / (ceil(sqrt(Float(largest)))*pitch))
        func position(_ n: Int, total: Int) -> Point3 {
            let columns = max(1,Int(ceil(sqrt(Double(total)))))
            let rows = (total+columns-1)/columns
            let row = n / columns
            let width = min(columns,total-row*columns)
            let x = Float(n%columns) - Float(width-1)*0.5
            let y = Float(rows-1)*0.5 - Float(row)
            return Point3(x,y,0)*pitch
        }
        var origins = [Int:Point3]()
        var start = Bench(), finish = Bench()
        var from = [Int:String](), to = [Int:String]()
        var active = Set<Int>()
        var index = 0
        var pools = [[String:[Int]]]()
        let turn = simd_quatf(angle:Float(trial.offset)*Float.pi/180,axis:[0,0,1])
        func add(_ r: Reagent, rotated: Bool, participating: Bool) -> [Int] {
            let model = r.molecule.model
            let origin = position(index,total:count)
            index += 1
            let base = start.next
            var ids = [Int]()
            for i in model.sites.keys.sorted() {
                let atom = model.sites[i]!
                let p = rotated ? turn.act(atom.p) : atom.p
                let id = start.insert(atom.element,at:origin+p)!
                ids.append(id)
                from[id] = r.symbol
                origins[id] = origin
                if participating { active.insert(id) } else { to[id] = r.symbol }
            }
            for bond in model.edges {
                start.edges.append(Bond(a:base+bond.a,b:base+bond.b,order:bond.order))
            }
            return ids
        }
        for _ in 0..<trial.batches {
            var ids = [Int]()
            for (j,r) in recipe.inputs.enumerated() {
                for _ in 0..<r.number { ids += add(r,rotated:j == 1,participating:true) }
            }
            pools.append(Dictionary(grouping:ids){ start.sites[$0]!.element })
        }
        for (j,n) in trial.excess.enumerated() {
            for _ in 0..<n { _ = add(recipe.inputs[j],rotated:j == 1,participating:false) }
        }
        start.selected = nil
        finish = start
        finish.edges.removeAll { active.contains($0.a) }
        func outputPoint(_ n: Int) -> Point3 { position(n,total:totalAfter) }
        var placed = 0
        for var pool in pools {
            for r in recipe.outputs {
                for _ in 0..<r.number {
                    let model = r.molecule.model
                    var map = [Int:Int]()
                    for i in model.sites.keys.sorted() {
                        let atom = model.sites[i]!
                        let id = pool[atom.element]!.removeFirst()
                        finish.sites[id]!.p = outputPoint(placed)+atom.p
                        map[i] = id
                        to[id] = r.symbol
                    }
                    for b in model.edges {
                        finish.edges.append(Bond(a:map[b.a]!,b:map[b.b]!,order:b.order))
                    }
                    placed += 1
                }
            }
        }
        if totalAfter != count && trial.batches > 0 {
            for part in start.parts where !active.contains(part[0]) {
                finish.shift(part, outputPoint(placed)-start.center(part))
                placed += 1
            }
        }
        before = start
        after = finish
        sources = from
        destinations = to
        participants = active
        var targets = [Int:Point3]()
        for pool in pools {
            let ids = pool.values.flatMap { $0 }.sorted()
            let middle = ids.reduce(Point3.zero) { $0 + origins[$1]! } / Float(ids.count)
            for id in ids { targets[id] = (middle - origins[id]!) * 0.42 }
        }
        centers = targets
    }
}

/// Animation coordinates in the table's frame. The initial approach keeps
/// each molecule rigid. A failed trial reverses the approach without edits.
struct Collision {
    let table: ReactionTable
    let start: [Int:Point3]
    let finish: [Int:Point3]
    let blocked: String?
    let ar: Bool
    init(_ trial: Trial, ar: Bool) {
        let layout = ReactionTable(trial)
        table = layout
        start = PullDynamics.world(layout.before,ar:ar)
        finish = PullDynamics.world(layout.after,ar:ar)
        self.ar = ar
        blocked = trial.blocked
    }
    func frame(_ t: Float) -> [Int:Point3] {
        if t <= 0 { return start }
        if t >= 1 { return blocked == nil ? finish : start }
        let approach = Docking.ease(min(1,t/0.4))
        let blend = Docking.ease((t-0.4)/0.6)
        var out = start
        for (id,p) in start {
            let d = table.centers[id] ?? .zero
            let moved = p + (ar ? Point3(d.x,0,-d.y) : d)*approach
            let target = blocked == nil ? finish[id]! : p
            var point = moved + (target-moved)*blend
            if blocked == nil && table.participants.contains(id) {
                point.y += sin(blend * .pi)*Float(id%3+1)*0.4
            }
            out[id] = point
        }
        return out
    }
}

import Foundation
import simd

/// Offline sketches use explicit hydrogens. The heavy atom sequence is a tree,
/// with each entry specifying a new atom, parent index and bond order.
struct Compound {
    let name: String
    let systematic: String
    let sketch: String
    let model: Bench
    let formula: String

    init(_ name: String, _ systematic: String, _ sketch: String, _ root: String,
         _ links: [(String, Int, Int)] = []) {
        self.name = name
        self.systematic = systematic
        self.sketch = sketch
        var g = Bench()
        g.insert(root, at: .zero)
        for (atom, parent, order) in links {
            guard g.append(atom, to: parent, order: order) else { preconditionFailure("Invalid reference graph") }
        }
        _ = g.fill()
        g.recenter()
        g.selected = 0
        model = g
        formula = g.formula(g.focus)
    }

    static let library: [Compound] = [
        Compound("Ethanol", "Ethanol", "CH₃–CH₂–OH", "C", [("C",0,1),("O",1,1)]),
        Compound("Dimethyl ether", "Methoxymethane", "CH₃–O–CH₃", "C", [("O",0,1),("C",1,1)]),
        Compound("Acetone", "Propan-2-one", "CH₃–CO–CH₃", "C", [("C",0,1),("C",1,1),("O",1,2)]),
        Compound("Propanal", "Propanal", "CH₃–CH₂–CHO", "C", [("C",0,1),("C",1,1),("O",2,2)]),
        Compound("1-Propanol", "Propan-1-ol", "CH₃–CH₂–CH₂–OH", "C", [("C",0,1),("C",1,1),("O",2,1)]),
        Compound("Isopropyl alcohol", "Propan-2-ol", "CH₃–CH(OH)–CH₃", "C", [("C",0,1),("C",1,1),("O",1,1)]),
        Compound("Ethyl methyl ether", "Methoxyethane", "CH₃–O–CH₂–CH₃", "C", [("O",0,1),("C",1,1),("C",2,1)]),
        Compound("Butane", "Butane", "CH₃–CH₂–CH₂–CH₃", "C", [("C",0,1),("C",1,1),("C",2,1)]),
        Compound("Isobutane", "2-Methylpropane", "CH₃–CH(CH₃)–CH₃", "C", [("C",0,1),("C",1,1),("C",1,1)]),
        Compound("Acetic acid", "Ethanoic acid", "CH₃–COOH", "C", [("C",0,1),("O",1,2),("O",1,1)]),
        Compound("Methyl formate", "Methyl methanoate", "H–COO–CH₃", "C", [("O",0,2),("O",0,1),("C",2,1)]),
        Compound("Propanoic acid", "Propanoic acid", "CH₃–CH₂–COOH", "C", [("C",0,1),("C",1,1),("O",2,2),("O",2,1)]),
        Compound("Methyl acetate", "Methyl ethanoate", "CH₃–COO–CH₃", "C", [("C",0,1),("O",1,2),("O",1,1),("C",3,1)]),
        Compound("Butanoic acid", "Butanoic acid", "CH₃–CH₂–CH₂–COOH", "C", [("C",0,1),("C",1,1),("C",2,1),("O",3,2),("O",3,1)]),
        Compound("Ethyl acetate", "Ethyl ethanoate", "CH₃–COO–CH₂–CH₃", "C", [("C",0,1),("O",1,2),("O",1,1),("C",3,1),("C",4,1)]),
        Compound("Glycerol", "Propane-1,2,3-triol", "HOCH₂–CH(OH)–CH₂OH", "C", [("C",0,1),("C",1,1),("O",0,1),("O",1,1),("O",2,1)]),
        Compound("Ethanal", "Ethanal", "CH₃–CHO", "C", [("C",0,1),("O",1,2)]),
        Compound("Methanal", "Methanal", "H₂C=O", "C", [("O",0,2)]),
        Compound("Methanol", "Methanol", "CH₃–OH", "C", [("O",0,1)]),
        Compound("Propane", "Propane", "CH₃–CH₂–CH₃", "C", [("C",0,1),("C",1,1)]),
        Compound("Ethane", "Ethane", "CH₃–CH₃", "C", [("C",0,1)]),
        Compound("Ethene", "Ethene", "CH₂=CH₂", "C", [("C",0,2)]),
        Compound("Ethyne", "Ethyne", "HC≡CH", "C", [("C",0,3)]),
        Compound("Hydrogen peroxide", "Hydrogen peroxide", "H–O–O–H", "O", [("O",0,1)]),
        Compound("Carbon dioxide", "Carbon dioxide", "O=C=O", "C", [("O",0,2),("O",0,2)]),
        Compound("Methane", "Methane", "CH₄", "C"),
        Compound("Oxygen", "Dioxygen", "O=O", "O", [("O",0,2)]),
        Compound("Nitrogen", "Dinitrogen", "N≡N", "N", [("N",0,3)]),
        Compound("Hydrogen", "Dihydrogen", "H–H", "H", [("H",0,1)]),
        Compound("Water", "Water", "H–O–H", "O"),
        Compound("Ammonia", "Ammonia", "NH₃", "N")
    ]

    static func named(_ name: String) -> Compound? { library.first { $0.name == name } }
    var alternatives: [Compound] { Self.library.filter { $0.formula == formula && $0.name != name } }
}

extension Bench {
    /// A local fingerprint can collide. Require a bijection preserving every
    /// element, charge and edge order before assigning a catalogue name.
    func matches(_ ids: [Int], _ target: Bench) -> Bool {
        guard ids.count == target.sites.count else { return false }
        func key(_ g: Bench, _ i: Int) -> String {
            let atom = g.sites[i]!
            let env = g.neighbors(i).map { g.edge(i,$0)!.symbol + g.sites[$0]!.element }.sorted()
            return atom.element + (atom.negative ? "-" : "") + env.joined()
        }
        let options = Dictionary(grouping: target.sites.keys) { key(target,$0) }
        let signatures = Dictionary(uniqueKeysWithValues: ids.map { ($0,key(self,$0)) })
        guard Dictionary(grouping: signatures.values, by: { $0 }).mapValues(\.count) == options.mapValues(\.count) else { return false }
        var mapping = [Int:Int]()
        var used = Set<Int>()
        // Match heavy atoms first to avoid branching on equivalent hydrogen leaves.
        let order = ids.sorted { options[signatures[$0]!]!.count < options[signatures[$1]!]!.count }
        func visit() -> Bool {
            if mapping.count == ids.count { return true }
            let remaining = order.filter { mapping[$0] == nil }
            let i = remaining.first { j in neighbors(j).contains { mapping[$0] != nil } } ?? remaining[0]
            for j in options[signatures[i]!]! where !used.contains(j) {
                guard mapping.allSatisfy({ a,b in edge(a,i)?.order == target.edge(b,j)?.order }) else { continue }
                mapping[i] = j
                used.insert(j)
                if visit() { return true }
                mapping.removeValue(forKey:i)
                used.remove(j)
            }
            return false
        }
        return visit()
    }

    /// Replace only the selected component. Reuse each original atom ID once.
    /// This is a structural comparison, never a proposed chemical pathway.
    func rearranged(as other: Compound) -> Bench? {
        let ids = focus
        guard !ids.isEmpty, formula(ids) == other.formula, ids.allSatisfy({ free($0) == 0 }),
              !matches(ids,other.model) else { return nil }
        var pool = Dictionary(grouping: ids) { sites[$0]!.element }
        var g = self
        let origin = center(ids)
        var map = [Int:Int]()
        for i in other.model.sites.keys.sorted() {
            let site = other.model.sites[i]!
            guard let id = pool[site.element]?.popLast() else { return nil }
            map[i] = id
            g.sites[id]!.p = origin + site.p
        }
        g.edges.removeAll { ids.contains($0.a) }
        for b in other.model.edges { g.edges.append(Bond(a:map[b.a]!,b:map[b.b]!,order:b.order)) }
        g.selected = ids.first { sites[$0]?.element == "O" } ?? selected
        return g
    }

    func shape(at i: Int) -> String? {
        guard let site = sites[i], free(i) == 0 else { return nil }
        let count = neighbors(i).count
        switch (count,site.lonePairs) {
        case (2,0): return "Linear · 180°"
        case (3,0): return "Trigonal planar · 120°"
        case (4,0): return "Tetrahedral · 109.5°"
        case (3,1): return "Trigonal pyramidal"
        case (2,1), (2,2): return "Bent"
        default: return nil
        }
    }

    func angles(at i: Int) -> [String] {
        guard let s = sites[i] else { return [] }
        let ns = neighbors(i).sorted()
        var results = [String]()
        for (index,a) in ns.enumerated() {
            for b in ns.dropFirst(index+1) {
                let u = sites[a]!.p - s.p, v = sites[b]!.p - s.p
                guard simd_length(u)*simd_length(v) > 0.00001 else { continue }
                let cosine = simd_dot(simd_normalize(u),simd_normalize(v))
                let angle = acos(max(-1,min(1,cosine))) * 180 / Float.pi
                let label = sites[a]!.element + "–" + s.element + "–" + sites[b]!.element
                results.append(label + String(format:"  %.1f°",angle))
            }
        }
        return results
    }
}

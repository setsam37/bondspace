import Foundation

/// One problem in the story. The ingredients are in the room, and every atom
/// taken apart has to end up in something finished.
struct Trouble {
    let from: Compound
    let want: Compound
    /// What the kid is thinking while you work.
    let ask: String
    /// True when the swap takes heat from the room.
    let chills: Bool
    let hints: [String]
    /// Real molecules that are no help, and what happens instead.
    let flops: [String:String]

    init(_ want: String, from: String, _ ask: String, chills: Bool, hints: [String], flops: [String:String] = [:]) {
        guard let a = Compound.named(from), let b = Compound.named(want) else { preconditionFailure("Missing compound") }
        self.from = a
        self.want = b
        self.ask = ask
        self.chills = chills
        self.hints = hints
        self.flops = flops
    }
    var start: Bench {
        var g = from.model
        g.selected = nil
        return g
    }
    func accepts(_ g: Bench) -> Bool { g.sites.mapValues(\.element) == from.model.sites.mapValues(\.element) }
    private func open(_ g: Bench) -> Int { g.sites.keys.reduce(0) { $0+g.free($1) } }
    private func made(_ g: Bench) -> Bool { g.parts.contains { g.matches($0,want.model) } }
    func solved(_ g: Bench) -> Bool { accepts(g) && open(g) == 0 && made(g) }
    /// Average bond energies, so approximate. Negative means the room paid.
    func room(_ g: Bench) -> Int? { g.released(from:start) }
    func names(_ g: Bench) -> [String] {
        g.parts.map { ids in
            let f = g.formula(ids)
            return Compound.library.first { $0.formula == f && g.matches(ids,$0.model) }?.name ?? f
        }
    }
    func status(_ g: Bench) -> String {
        let left = open(g)
        if left > 0 {
            let ends = "\(left) open end\(left == 1 ? "" : "s")"
            return made(g) ? "That’s \(want.name.lowercased())! But \(ends) left over. Give them a partner."
                : ends + ". Everything has to end up finished."
        }
        let all = names(g)
        if all == [from.name] { return "This is \(from.name.lowercased()). Pull a bond apart to begin." }
        if let flop = all.compactMap({ flops[$0] }).first { return flop }
        return "Finished, but \(all.map { $0.lowercased(keepingFormula:true) }.joined(separator:" and ")) won’t help. Undo and try again."
    }
}

private extension String {
    /// Compound names go lower case inside a sentence. Formulas do not.
    func lowercased(keepingFormula: Bool) -> String {
        dropFirst().contains { $0.isLowercase } ? prefix(1).lowercased()+dropFirst() : self
    }
}

struct Page {
    let caption: String
    let line: String
    let art: Art
    /// The speech bubble belongs to someone other than the kid.
    var other = false
}
enum Beat { case page(Page), trouble(Trouble) }

enum Story {
    static let title = "The Supply Room"
    static let note = "The atoms and bonds are real. The superpower isn’t. In real life these changes need heat, catalysts and a lab, so don’t try them with real bottles."
    static let chapter: [Beat] = [
        .page(Page(caption:"Friday, 3:41 p.m.",line:"The supply room door closed behind me. It won’t open.",art:.door)),
        .page(Page(caption:"It gets worse.",line:"I superglued my hand to a desk. I need acetone. It dissolves superglue.",art:.glued)),
        .page(Page(caption:"Since Tuesday, I can see what things are made of. And move it.",line:"Rubbing alcohol! That’s almost acetone. It just has two hydrogens too many.",art:.power)),
        .trouble(Trouble("Acetone",from:"Isopropyl alcohol","Two hydrogens have to go. Then I’ve got acetone.",chills:true,hints:[
            "Acetone has a C=O in the middle. Right now that oxygen is holding a hydrogen.",
            "One hydrogen comes off the oxygen. The other comes off the middle carbon.",
            "Pull both hydrogens off. Tap the C–O bond and make it double. Then join the two hydrogens to each other."])),
        .page(Page(caption:"Pop.",line:"Free! But why is it freezing in here? Oh. That swap took heat from the room.",art:.cold)),
        .page(Page(caption:"New problem. My hands are disgusting.",line:"No sink. Just wart-freeze spray. It has the same atoms as hand sanitizer, in the wrong order.",art:.dirty)),
        .trouble(Trouble("Ethanol",from:"Dimethyl ether","Same atoms, new order. I need ethanol.",chills:false,hints:[
            "In ethanol the two carbons touch. Right now the oxygen is in the way.",
            "The oxygen should end up holding a hydrogen. Which carbon can spare one?",
            "Cut one C–O bond. Pull a hydrogen off the carbon that still has the oxygen or the one that lost it. Join C to C, and give the oxygen a hydrogen."])),
        .page(Page(caption:"Squeaky clean.",line:"And it’s warm again. Putting that one together gave heat back.",art:.clean)),
        .page(Page(caption:"New new problem. I’m starving.",line:"This banana is a rock. Ripe fruit gives off ethene, and I’ve still got some ethanol.",art:.hungry)),
        .trouble(Trouble("Ethene",from:"Ethanol","Ethene for the banana. Maybe the leftovers are useful too.",chills:true,hints:[
            "Ethene is just two carbons and four hydrogens. What has to leave?",
            "If the oxygen takes one extra hydrogen with it, you also get water.",
            "Cut the C–O bond. Pull a hydrogen off the other carbon. Give it to the oxygen, then make C–C double."],
            flops:["Ethanal":"That’s ethanal. It smells like green apples, which doesn’t help a green banana.",
                   "Methane":"Now it’s natural gas. In a locked room. Undo that."])),
        .page(Page(caption:"Ethene for the banana. A sip of water for me.",line:"It’ll be ripe any second now.",art:.ripen)),
        .page(Page(caption:"4:10 p.m.",line:"Okay. It might be Sunday.",art:.waiting)),
        .page(Page(caption:"4:11 p.m.",line:"Kid. It’s a pull door.",art:.pull,other:true))
    ]
}

struct StoryProgress {
    private(set) var beat = 0
    var won = false
    init(beat: Int = 0) { self.beat = Story.chapter.indices.contains(beat) ? beat : 0 }
    var page: Page? { if case .page(let p) = Story.chapter[beat] { return p }; return nil }
    var trouble: Trouble? { if case .trouble(let t) = Story.chapter[beat] { return t }; return nil }
    var finished: Bool { beat == Story.chapter.count-1 }
    @discardableResult mutating func advance() -> Bool {
        guard !finished, page != nil || won else { return false }
        beat += 1
        won = false
        return true
    }
    @discardableResult mutating func back() -> Bool {
        guard beat > 0 else { return false }
        beat -= 1
        won = false
        return true
    }
}

/// Type a name, a nickname or a formula. Everything here works offline.
enum Notebook {
    private static let nicknames: [String:[String]] = [
        "Ethanol":["hand sanitizer","drinking alcohol","grain alcohol","alcohol"],
        "Isopropyl alcohol":["isopropanol","rubbing alcohol","2-propanol"],
        "Dimethyl ether":["wart freeze","wart-freeze spray"],
        "Acetone":["nail polish remover","propanone"],
        "Acetic acid":["vinegar"], "Ethanal":["acetaldehyde"], "Methanal":["formaldehyde"],
        "Methanol":["wood alcohol"], "Ethene":["ethylene"], "Ethyne":["acetylene"],
        "Methane":["natural gas"], "Propane":["camping gas","grill gas"], "Butane":["lighter fluid"],
        "Carbon dioxide":["dry ice"], "Glycerol":["glycerin","glycerine"], "Hydrogen peroxide":["peroxide"],
        "1-Propanol":["propanol"], "Ammonia":["window cleaner"]
    ]
    private static func plain(_ s: String) -> String {
        String(s.map { c in "₀₁₂₃₄₅₆₇₈₉".firstIndex(of:c).map { Character(String("₀₁₂₃₄₅₆₇₈₉".distance(from:"₀₁₂₃₄₅₆₇₈₉".startIndex,to:$0))) } ?? c })
    }
    /// Atom counts from a formula such as C3H8O or CH3CH2OH.
    static func atoms(_ text: String) -> [String:Int]? {
        var out = [String:Int](), last: String?, digits = ""
        func close() -> Bool {
            guard let e = last else { return digits.isEmpty }
            guard digits.count < 3 else { return false }
            out[e,default:0] += Int(digits) ?? 1
            return true
        }
        for c in plain(text).uppercased() {
            if c.isNumber { digits.append(c); continue }
            guard "CHNO".contains(c), close() else { return nil }
            last = String(c)
            digits = ""
        }
        return last != nil && close() ? out : nil
    }
    static func find(_ text: String) -> [Compound] {
        let q = plain(text).lowercased().trimmingCharacters(in:.whitespacesAndNewlines)
        guard !q.isEmpty else { return Compound.library }
        func words(_ c: Compound) -> [String] { ([c.name,c.systematic]+(nicknames[c.name] ?? [])).map { $0.lowercased() } }
        func condensed(_ c: Compound) -> String { plain(c.sketch).lowercased().filter { $0.isLetter || $0.isNumber } }
        // Best match first: exact name, exact drawing, formula, part of a name.
        var ranked = Compound.library.compactMap { c -> (Compound,Int)? in
            if words(c).contains(q) { return (c,0) }
            if condensed(c) == q.filter({ $0.isLetter || $0.isNumber }) { return (c,1) }
            if let want = atoms(q), want == Puzzle.counts(c.model) { return (c,2) }
            if q.count > 2, words(c).contains(where:{ $0.contains(q) }) { return (c,3) }
            return nil
        }
        if ranked.isEmpty && q.count >= 5 {
            ranked = Compound.library.compactMap { c in
                let d = words(c).map { slips($0,q) }.min() ?? 9
                return d <= (q.count > 8 ? 3 : 2) ? (c,d) : nil
            }
        }
        return ranked.enumerated().sorted { ($0.element.1,$0.offset) < ($1.element.1,$1.offset) }.map(\.element.0)
    }
    /// Letters to change to turn one word into the other.
    private static func slips(_ a: String, _ b: String) -> Int {
        let b = Array(b)
        var row = Array(0...b.count)
        for (i,x) in a.enumerated() {
            var next = [i+1]
            for (j,y) in b.enumerated() { next.append(min(next[j]+1,row[j+1]+1,row[j]+(x == y ? 0 : 1))) }
            row = next
        }
        return row[b.count]
    }
}

extension Structure {
    /// The same guided build as the bundled models. Each atom joins one that
    /// is already there.
    init(guide c: Compound) {
        let ids = c.model.sites.keys.sorted(), place = Dictionary(uniqueKeysWithValues:ids.enumerated().map { ($0.element,$0.offset) })
        self.init(id:-1,name:c.name,source:"Notebook",formula:c.formula,fact:c.name == c.systematic ? c.sketch : c.systematic + "  ·  " + c.sketch,
                  atoms:ids.map { i in let s = c.model.sites[i]!; return Atom(e:s.element,x:s.p.x,y:s.p.y,z:s.p.z) },
                  bonds:c.model.edges.map { b in
                      let i = place[b.a]!, j = place[b.b]!
                      return Bond(a:min(i,j),b:max(i,j),order:b.order)
                  }.sorted { $0.b < $1.b })
    }
    /// Plain instructions for the atom at this position.
    func step(_ n: Int) -> String {
        guard atoms.indices.contains(n), let b = bonds.first(where:{ $0.b == n }) else { return "" }
        let new = atoms[n].title.lowercased(), old = atoms[b.a].title.lowercased()
        let article = new == "oxygen" ? "an" : "a"
        return ["","Put \(article) \(new) on the \(old).","Double-bond \(article) \(new) to the \(old).","Triple-bond \(article) \(new) to the \(old)."][b.order]
    }
}

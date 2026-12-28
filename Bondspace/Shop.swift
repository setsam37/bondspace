import Foundation
import simd

/// Something on the shelf. It may be more than one molecule.
struct Stock {
    let label: String
    let parts: [Compound]
    init(_ label: String, _ names: String...) {
        self.label = label
        parts = names.map { name in
            guard let c = Compound.named(name) else { preconditionFailure("Missing \(name)") }
            return c
        }
    }
    var start: Bench {
        var g = Bench()
        let wide = parts.map { c in (c.model.sites.values.map { abs($0.p.x)+$0.atom.radius }.max() ?? 1)+0.9 }
        var x = -wide.reduce(0,+)
        for (c,w) in zip(parts,wide) {
            _ = g.addModel(Structure(guide:c),at:[x+w,0,0])
            x += 2*w
        }
        g.selected = nil
        return g
    }
    var formula: String { Dictionary(grouping:parts,by:\.formula).sorted { $0.key < $1.key }.map { ($0.value.count > 1 ? "\($0.value.count) " : "")+$0.key }.joined(separator:" + ") }
    func accepts(_ g: Bench) -> Bool { g.sites.mapValues(\.element) == start.sites.mapValues(\.element) }
    /// Whether the atoms are there at all, not whether it is easy.
    func couldMake(_ c: Compound) -> Bool {
        let have = Puzzle.counts(start)
        return Puzzle.counts(c.model).allSatisfy { have[$0.key,default:0] >= $0.value }
    }
}

struct Order {
    let customer: String
    let need: String
    let want: Compound
    let clue: String
    let thanks: String
    let amount: String
    let moles: Double
    /// Share of the atoms, by mass, that the least wasteful route puts in the bottle.
    let best: Double
    let shelf: [Stock]
    let flops: [String:String]
    let anything: String

    init(_ customer: String, _ need: String, want: String, clue: String, thanks: String, amount: String, moles: Double, best: Double,
         shelf: [Stock], flops: [String:String], anything: String) {
        guard let c = Compound.named(want) else { preconditionFailure("Missing \(want)") }
        self.customer = customer; self.need = need; self.want = c; self.clue = clue; self.thanks = thanks
        self.amount = amount; self.moles = moles; self.best = best; self.shelf = shelf; self.flops = flops; self.anything = anything
    }
    func reaction(to name: String) -> String { name == want.name ? thanks : flops[name] ?? anything }
}

enum Shop {
    static let title = "The Molecule Counter"
    static let orders: [Order] = [
        Order("Bex","This nail polish has been on for three weeks. Get it off me.",want:"Acetone",
              clue:"It dissolves nail polish. Three carbons, with a C=O in the middle.",
              thanks:"Ten clean nails! You’re a wizard.",amount:"100 mL bottle",moles:1.36,best:0.967,
              shelf:[Stock("Rubbing alcohol","Isopropyl alcohol"),Stock("Vinegar","Acetic acid"),Stock("Glycerin","Glycerol")],
              flops:["Hydrogen":"It floated away. So did my patience.","Isopropyl alcohol":"This is just rubbing alcohol. Now it’s smudged AND purple.",
                     "Glycerol":"Great. Now my nail polish is moisturized.","Acetic acid":"My nails smell like a salad.",
                     "Hydrogen peroxide":"You bleached my sleeve!","Water":"Water. You gave me water."],
              anything:"Nope. Still purple."),
        Order("Otis","My soda went flat. Can you make it fizzy again?",want:"Carbon dioxide",
              clue:"The gas in fizzy drinks. One carbon between two oxygens, both double bonds.",
              thanks:"It’s fizzy! It went up my nose! Best day ever.",amount:"enough for one can",moles:0.05,best:0.733,
              shelf:[Stock("Peroxide","Hydrogen peroxide"),Stock("Natural gas","Methane"),Stock("Vinegar","Acetic acid")],
              flops:["Methane":"It burped at me. Is soda supposed to do that?","Acetic acid":"It’s sour soda now.",
                     "Hydrogen peroxide":"The label says DO NOT DRINK. I can read, you know.","Hydrogen":"My cup floated off a bit."],
              anything:"It’s still flat."),
        Order("Marlo","I’ve hiked nine hours and my bottle’s empty. Please.",want:"Water",
              clue:"You know this one. One oxygen, two hydrogens.",
              thanks:"Ohhh. That’s the best thing I’ve ever tasted.",amount:"a tall glass",moles:13.9,best:0.529,
              shelf:[Stock("Hand sanitizer","Ethanol"),Stock("Peroxide, two of them","Hydrogen peroxide","Hydrogen peroxide"),Stock("Camping gas","Propane")],
              flops:["Oxygen":"Refreshing. But I was going to drink it, not breathe it.","Hydrogen peroxide":"That’s peroxide! You can’t drink that!",
                     "Ethene":"The glass is full of gas. I’m still thirsty.","Ethanol":"Hand sanitizer. In a glass. Really?","Propane":"I have camping gas. I have nothing BUT camping gas."],
              anything:"I can’t drink that."),
        Order("Mrs. Oduya","Guests at six, and these avocados are like rocks.",want:"Ethene",
              clue:"The gas ripe fruit gives off. Two carbons sharing a double bond, and only hydrogen besides.",
              thanks:"One bag, one night, perfect guacamole. I’ll tell them seven. Tomorrow.",amount:"a bag of gas",moles:0.01,best:0.636,
              shelf:[Stock("Camping gas","Propane"),Stock("Natural gas","Methane"),Stock("Hand sanitizer","Ethanol")],
              flops:["Water":"Dear, you don’t water an avocado after you’ve picked it.","Methane":"That’s for the stove, not the fruit.",
                     "Ethanal":"It smells of green apples. These are avocados.","Ethane":"So close, dear. Nothing’s happening.","Ethanol":"Clean avocados. Still rocks."],
              anything:"Still rocks, dear."),
        Order("Chef Lark","My salad has no zing! It needs something SOUR!",want:"Acetic acid",
              clue:"It makes vinegar sour. Two carbons touch, and one of them holds both oxygens.",
              thanks:"Sour! Sharp! I’ll water it down to five percent, and voilà, vinegar.",amount:"a big spoonful",moles:0.26,best:0.769,
              shelf:[Stock("Natural gas","Methane"),Stock("Glycerin","Glycerol"),Stock("Wine and air","Ethanol","Oxygen")],
              flops:["Water":"A WET salad. Wonderful.","Ethanol":"This is the wine again. Without the wine.","Methanol":"That’s poison! Out of my kitchen!",
                     "Ethanal":"Green apples? On THIS salad?","Glycerol":"It’s sweet! I said SOUR!","Methyl formate":"The right atoms, the wrong order. Like my last waiter."],
              anything:"No zing! None!")
    ]
    static func mass(_ g: Bench, _ ids: [Int]) -> Int {
        ids.reduce(0) { $0+(["H":1,"C":12,"N":14,"O":16][g.sites[$1]?.element ?? ""] ?? 0) }
    }
    static func open(_ g: Bench) -> Int { g.sites.keys.reduce(0) { $0+g.free($1) } }
    /// What is on the bench, by name, with the share of all atoms in each.
    static func made(_ g: Bench) -> [(name: String, count: Int, share: Double)] {
        let all = Double(max(1,mass(g,Array(g.sites.keys))))
        var out = [(name: String, count: Int, share: Double)]()
        for ids in g.parts {
            let f = g.formula(ids), m = Double(mass(g,ids))/all
            let name = Compound.library.first { $0.formula == f && g.matches(ids,$0.model) }?.name ?? f
            if let k = out.firstIndex(where:{ $0.name == name }) { out[k].count += 1; out[k].share += m }
            else { out.append((name,1,m)) }
        }
        return out.sorted { $0.share > $1.share }
    }
}

/// One molecule doubles until there is enough to fill the bottle.
struct Filling {
    let full: Double
    private(set) var doublings = 0.0
    init(moles: Double) { full = log2(moles*6.022e23) }
    /// 1 is the line on the bottle.
    var level: Double { pow(2,doublings-full) }
    var spilled: Bool { level >= 1.25 }
    /// Fast while there is nothing to see, slow enough to stop on the line.
    mutating func pour(_ dt: Double) {
        guard !spilled else { return }
        let left = full-doublings
        doublings = min(full+log2(1.25),doublings+dt*(left > 5 ? 19 : left > 1 ? 1.7 : 0.55))
    }
    var text: String { Self.words(pow(2,doublings.rounded(.down))) }
    static func words(_ x: Double) -> String {
        if x < 1e6 {
            let digits = Array(String(Int(x)))
            return String(digits.enumerated().flatMap { i,c in i > 0 && (digits.count-i)%3 == 0 ? [",",c] : [c] })
        }
        var power = Int(log10(x)), lead = (x/pow(10,Double(power))*10).rounded()/10
        if lead >= 10 { lead = 1; power += 1 }
        return String(format:"%.1f",lead)+" × 10"+String(String(power).map { Array("⁰¹²³⁴⁵⁶⁷⁸⁹")[$0.wholeNumberValue!] })
    }
}

struct ShopScore {
    let right: Bool
    let atoms, fill, wait: Int
    let tip: Double
    var order: Int { right ? 100 : 0 }
}

struct ShopProgress {
    enum Stage { case front, shelf, bench, fill, served, closed }
    private(set) var index = 0
    private(set) var stage = Stage.front
    private(set) var stock: Stock?
    private(set) var bottled = ""
    private(set) var score: ShopScore?
    private(set) var tips = 0.0
    private(set) var served = 0
    private(set) var clock = 0.0
    private var share = 0.0
    var order: Order { Shop.orders[index] }

    mutating func takeOrder() { if stage == .front { stage = .shelf; clock = 0 } }
    /// Changing your mind is allowed. It only costs time.
    mutating func backToShelf() { if stage == .bench { stage = .shelf; stock = nil } }
    @discardableResult mutating func takeStock(_ i: Int) -> Bool {
        guard stage == .shelf, order.shelf.indices.contains(i) else { return false }
        stock = order.shelf[i]
        stage = .bench
        return true
    }
    mutating func wait(_ dt: Double) { if stage == .shelf || stage == .bench { clock += dt } }
    @discardableResult mutating func bottle(_ name: String, share: Double) -> Bool {
        guard stage == .bench else { return false }
        bottled = name
        self.share = share
        stage = .fill
        return true
    }
    mutating func serve(level: Double) {
        guard stage == .fill else { return }
        let right = bottled == order.want.name, miss = max(0,abs(level-1)-0.05)
        let atoms = right ? min(100,Int((share/order.best*100).rounded())) : 0
        let fill = level > 1.249 ? 30 : max(0,Int((100-miss*160).rounded())), wait = max(40,min(100,Int(100-(clock-60)/3)))
        let average = Double(atoms+fill+wait)/300
        let s = ShopScore(right:right,atoms:atoms,fill:fill,wait:wait,tip:right ? ((1+4*average)*4).rounded()/4 : 0)
        score = s
        tips += s.tip
        if right { served += 1 }
        stage = .served
    }
    mutating func next() {
        guard stage == .served else { return }
        stock = nil
        score = nil
        bottled = ""
        if index+1 < Shop.orders.count { index += 1; stage = .front } else { stage = .closed }
    }
}

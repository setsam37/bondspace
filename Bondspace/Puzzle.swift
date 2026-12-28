import Foundation
import simd

/// How much of the answer a round gives away.
enum Level: String, CaseIterable, Identifiable {
    case see = "See it", glimpse = "Glimpse", name = "Name it", riddle = "Riddle"
    var id: String { rawValue }
    var rule: String {
        switch self {
        case .see: return "The model stays on screen."
        case .glimpse: return "The model shows for five seconds, then it’s gone."
        case .name: return "Only the name and formula."
        case .riddle: return "Only a clue. Work out what it is, then build it."
        }
    }
    var icon: String {
        switch self { case .see: return "eye"; case .glimpse: return "timer"; case .name: return "textformat"; case .riddle: return "questionmark.bubble" }
    }
    var harder: Level? { Self.allCases.firstIndex(of:self).flatMap { Self.allCases.dropFirst($0+1).first } }
}

/// The target model's time on screen. The frame loop counts it down, so it
/// waits while a sheet is open or the table has not been found.
struct Glance {
    static let length = 5.0
    let level: Level
    private(set) var left: Double
    private(set) var peeks = 0
    init(_ level: Level) {
        self.level = level
        left = level == .glimpse ? Self.length : 0
    }
    var showing: Bool { level == .see || left > 0 }
    var seconds: Int { Int(left.rounded(.up)) }
    mutating func advance(_ dt: Double) { left = max(0,left-dt) }
    mutating func peek() {
        guard !showing else { return }
        left = Self.length
        peeks += 1
    }
}

struct Puzzle: Identifiable {
    let target: Compound
    let source: Compound?
    let clue: String
    let riddle: String
    let choices: [Family]
    let answer: Family?
    var id: String { (source?.name ?? "Build") + "/" + target.name }
    var isRepair: Bool { source != nil }
    var elements: [String] { ["C","N","O","H"].filter { inventory[$0] != nil } }
    let inventory: [String:Int]
    var start: Bench {
        var g = source?.model ?? Bench()
        g.selected = nil
        return g
    }

    init(_ name: String, _ clue: String, _ riddle: String, from: String? = nil, choices: [Family] = []) {
        guard let goal = Compound.named(name) else { preconditionFailure("Missing target") }
        target = goal
        source = from.flatMap(Compound.named)
        self.clue = clue
        self.riddle = riddle
        self.choices = choices
        inventory = Self.counts(goal.model)
        let families = goal.model.insight(goal.model.focus,catalog:[]).families
        answer = choices.first { families.contains($0) }
        precondition(from == nil || (source?.formula == goal.formula && answer != nil))
    }

    static let rounds: [Puzzle] = [
        Puzzle("Water","Oxygen has room for two single bonds. Use one hydrogen on each side.",
               "Most of you is made of me."),
        Puzzle("Methane","One carbon connects to four hydrogens. None of the hydrogens touch each other.",
               "My one carbon holds nothing but hydrogen. I heat a lot of kitchens."),
        Puzzle("Ammonia","Nitrogen has three neighbors. Leave room for its lone pair.",
               "My center atom keeps one pair of electrons to itself. You’ve smelled me in window cleaner."),
        Puzzle("Carbon dioxide","The central carbon needs two double bonds. Change the bond order with the lines button.",
               "You’re breathing me out right now. Three atoms in a line, and not one single bond."),
        Puzzle("Ethene","Connect the carbons with a double bond. Each carbon still needs two hydrogens.",
               "Ripening fruit gives me off. My two carbons share four electrons."),
        Puzzle("Ethyne","A triple bond leaves each carbon room for one hydrogen.",
               "Welders burn me. My two carbons share six electrons."),
        Puzzle("Methanol","Which atom can sit between carbon and a hydrogen?",
               "Take water and swap one hydrogen for a carbon. Never drink me."),
        Puzzle("Ethanol","Connect the two carbons first. Only one of them touches oxygen.",
               "Take water and swap one hydrogen for a chain of two carbons."),
        Puzzle("Acetic acid","One carbon touches both oxygens. One oxygen also carries a hydrogen.",
               "I make vinegar sour. My carbons touch, and one of them holds both oxygens, one by a double bond."),
        Puzzle("Ethanol","Open one C–O bond and one C–H bond on the other carbon. Join C to C and O to H.",
               "Same atoms, but my oxygen touches only one carbon. I’m in hand sanitizer.",
               from:"Dimethyl ether",choices:[.ether,.alcohol,.ketone]),
        Puzzle("Dimethyl ether","Detach the hydrogen from oxygen and separate the carbons. Put oxygen between the carbons.",
               "Same atoms, but not one hydrogen touches my oxygen.",
               from:"Ethanol",choices:[.ether,.ester,.alcohol]),
        Puzzle("Acetone","Move the double-bonded oxygen to the middle carbon. Swap two hydrogens back to the end.",
               "I take off nail polish. Both my end carbons hold three hydrogens and no oxygen.",
               from:"Propanal",choices:[.alcohol,.aldehyde,.ketone]),
        Puzzle("Propanal","Keep the C=O together and give that carbon a hydrogen and just one carbon neighbor.",
               "Same atoms, but my double-bonded oxygen sits at the very end of my chain.",
               from:"Acetone",choices:[.aldehyde,.ether,.ketone]),
        Puzzle("Isopropyl alcohol","Move the OH group to the middle carbon. One hydrogen needs to move the other way.",
               "My oxygen sits on the middle carbon and still holds a hydrogen. Look in the first-aid aisle.",
               from:"1-Propanol",choices:[.ether,.alcohol,.acid]),
        Puzzle("Methyl formate","Keep the C=O. Exchange the methyl group on the carbonyl carbon with the hydrogen on O.",
               "My two carbons never touch, and I still have one double bond.",
               from:"Acetic acid",choices:[.acid,.ketone,.ester])
    ]

    static func counts(_ g: Bench) -> [String:Int] {
        Dictionary(grouping:g.sites.values,by:\.element).mapValues(\.count)
    }
    func remaining(_ element: String, in g: Bench) -> Int {
        (inventory[element] ?? 0) - g.sites.values.filter { $0.element == element }.count
    }
    func accepts(_ g: Bench) -> Bool {
        let counts = Self.counts(g)
        if let source {
            return g.sites.mapValues(\.element) == source.model.sites.mapValues(\.element)
        }
        return counts.allSatisfy { $1 <= (inventory[$0] ?? 0) }
    }
    func matches(_ g: Bench) -> Bool {
        guard accepts(g), g.sites.count == target.model.sites.count, g.edges.count == target.model.edges.count,
              let first = g.sites.keys.min(), g.fragment(first).count == g.sites.count else { return false }
        return g.matches(g.sites.keys.sorted(),target.model)
    }

    /// The name of a finished molecule that is not this round's answer, or an
    /// empty string if it has no name here. Nil while anything is unfinished.
    func rival(_ g: Bench) -> String? {
        guard Self.counts(g) == inventory, let first = g.sites.keys.min(),
              g.fragment(first).count == g.sites.count,
              g.sites.keys.allSatisfy({ g.free($0) == 0 }), !matches(g) else { return nil }
        let ids = g.sites.keys.sorted()
        return Compound.library.first { $0.formula == target.formula && g.matches(ids,$0.model) }?.name ?? ""
    }

    /// Give one local clue on request. Never assign a specific atom ID to
    /// an equivalent site or require the target's coordinates.
    func hint(for g: Bench) -> String {
        if g.edges.isEmpty { return clue }
        func kinds(_ graph: Bench) -> [String:Int] {
            let names = graph.edges.map { b in
                [graph.sites[b.a]!.element,graph.sites[b.b]!.element].sorted().joined(separator:b.symbol)
            }
            return Dictionary(grouping:names,by:{$0}).mapValues(\.count)
        }
        let needed = kinds(target.model)
        for (bond,n) in kinds(g).sorted(by: { $0.key < $1.key }) where n > (needed[bond] ?? 0) {
            return "Check \(bond). You have \(n), the target has \(needed[bond] ?? 0)."
        }
        if g.parts.count > 1 {
            return "Tap an open atom on each piece and choose Join. You can also drag a loose atom."
        }
        return clue
    }
}

struct PuzzleProgress {
    var index = 0
    var level = Level.see
    /// One entry per round and level. See it keeps the plain round name, so
    /// wins saved before there were levels still count.
    var solved = Set<String>()
    var classified = false
    var wrong: Family?
    var round: Puzzle { Puzzle.rounds[index] }
    static func token(_ i: Int, _ level: Level) -> String {
        Puzzle.rounds[i].id + (level == .see ? "" : "#" + level.rawValue)
    }
    static let known: Set<String> = Set(Puzzle.rounds.indices.flatMap { i in Level.allCases.map { token(i,$0) } })
    func isSolved(_ i: Int) -> Bool { solved.contains(Self.token(i,level)) }
    var count: Int { Puzzle.rounds.indices.filter(isSolved).count }
    var next: Int? {
        for step in 1...Puzzle.rounds.count {
            let i = (index+step) % Puzzle.rounds.count
            if !isSolved(i) { return i }
        }
        return nil
    }
    mutating func check(_ g: Bench) {
        if !round.matches(g) {
            classified = false
            wrong = nil
        } else if !round.isRepair || classified {
            solved.insert(Self.token(index,level))
        }
    }
    mutating func classify(_ choice: Family, in g: Bench) {
        guard round.isRepair, round.matches(g), !classified, round.choices.contains(choice) else { return }
        classified = choice == round.answer
        wrong = classified ? nil : choice
        check(g)
    }
}

extension Bench {
    /// The same cut is available without a long press for hard-to-grab hydrogens.
    mutating func cutForPuzzle(_ bond: Bond) {
        guard let edge = edge(bond.a,bond.b) else { return }
        let d = sites[edge.b]!.p - sites[edge.a]!.p
        let n = simd_length(d)
        let axis = n > 0.01 ? d/n : Point3(1,0,0)
        split(edge,by:.zero)
        let a = fragment(edge.a), b = fragment(edge.b)
        if !a.contains(edge.b) {
            let offset = simd_length(Point3(axis.x,axis.y,0)) < 0.4 ? Point3(1.5,0.5,0) : axis*1.8
            shift(a,-offset*Float(b.count)/Float(a.count+b.count))
            shift(b,offset*Float(a.count)/Float(a.count+b.count))
        }
    }
}

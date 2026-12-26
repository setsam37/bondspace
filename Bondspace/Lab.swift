import SwiftUI
import RealityKit
import ARKit
import AVFoundation
import Vision
import CoreImage
import simd

enum Mode: String, CaseIterable {
    case sandbox = "Sandbox", explore = "Explore", build = "Build", react = "React"
    var icon: String {
        switch self { case .sandbox: return "atom"; case .explore: return "safari"; case .build: return "cube"; case .react: return "flask" }
    }
}
enum Panel: String, Identifiable {
    case info, models, scan, bench
    var id: String { rawValue }
}
enum Phase { case question, tracing, products }

@MainActor
final class Lab: NSObject, ObservableObject {
    let catalog: [Structure]
    @Published var mode: Mode = .sandbox
    @Published var id = 0
    @Published var count = 1
    @Published var panel: Panel?
    @Published var isAR = false
    @Published var ready = false
    @Published var planted = false
    @Published var notice = ""
    @Published var phase: Phase = .question
    @Published var mix = Reaction()
    @Published var query = ""
    @Published var reading = false
    @Published var scanNote = ""
    private var readID = UUID()
    private var clearTask: Task<Void, Never>?
    private var permissionTask: Task<Void, Never>?
    @Published var bench = Bench.starter
    @Published var timeline = Timeline()
    @Published var tool = BenchTool.free
    @Published var showElements = false
    @Published var order = 1
    @Published var layers = Layers()
    @Published var tension: Tension?
    @Published var electrons: ElectronPath = .share
    @Published var chosen: Bond?
    @Published var partner: Int?
    @Published var coach = UserDefaults.standard.integer(forKey:"coach")
    let senses = Senses()
    /// Top of the floating tray in window coordinates. A drag below it cancels.
    var trayTop = CGFloat.infinity
    let scene = LabScene()
    var structure: Structure { catalog[id] }
    var active: Bool { !isAR || planted }
    var next: Bond? { count < structure.atoms.count ? structure.bonds.first(where: { $0.b == count }) : nil }
    var supported: Bool {
        #if targetEnvironment(simulator)
        false
        #else
        ARWorldTrackingConfiguration.isSupported
        #endif
    }

    override init() {
        guard let url = Bundle.main.url(forResource: "Structures", withExtension: "json"),
              let data = try? Data(contentsOf: url), let models = try? Structure.decode(data) else {
            fatalError("Missing bundled Structures.json")
        }
        catalog = models
        super.init()
        scene.lab = self
    }

    func say(_ text: String, seconds: Double = 2.5) {
        clearTask?.cancel()
        notice = text
        clearTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(seconds))
            if !Task.isCancelled { self?.notice = "" }
        }
    }

    func toggleAR() {
        if isAR { preview(); return }
        guard supported else { say("World tracking needs a compatible iPhone."); return }
        permissionTask?.cancel()
        permissionTask = Task {
            let allowed = await AVCaptureDevice.requestAccess(for: .video)
            guard !Task.isCancelled else { return }
            guard allowed else { say("Allow camera access in Settings to use AR.", seconds: 5); return }
            resetStage()
            isAR = true
        }
    }
    func preview() {
        permissionTask?.cancel()
        resetStage()
        isAR = false
    }
    func resetStage() {
        ready = false
        planted = false
        notice = ""
        if phase == .tracing { phase = .question }
        scene.clear()
    }
    func choose(_ newMode: Mode, _ newID: Int? = nil) {
        let previous = id
        showElements = false
        mode = newMode
        id = newID ?? (newMode == .build && !Structure.builds.contains(previous) ? 5 : previous)
        phase = .question
        count = 1
        panel = nil
        notice = ""
        scene.render(reset: true)
    }
    func addAtom() {
        guard mode == .build, active, let bond = next else { return }
        let energy = bond.energy(structure) ?? 0
        count += 1
        scene.render()
        scene.burst(at: bond.b, energy: energy)
        senses.play(.bond(order:bond.order,energy:energy))
        say("\(bond.key(structure))  ·  ≈ \(energy) kJ/mol average", seconds: 1.7)
    }
    func undo() {
        count = max(count - 1,1)
        notice = ""
        scene.render()
    }
    func answer(_ correct: Bool) {
        guard active, phase == .question, mode == .react else { return }
        guard correct else { say("Both vinegar carbons stay in acetate. Try again."); return }
        phase = .tracing
        notice = ""
        scene.react()
    }
    func openScan() {
        readID = UUID()
        reading = false
        query = ""
        scanNote = "Use a product name. A label suggests a typical component, not a chemical test."
        if isAR, let frame = scene.view?.session.currentFrame {
            recognize(frame.capturedImage)
        } else {
            scanNote = "Switch to AR to read a label with the camera, or type a name below."
        }
        panel = .scan
    }
    private func recognize(_ buffer: CVPixelBuffer) {
        let frame = CIImage(cvPixelBuffer: buffer)
        guard let snapshot = CIContext().createCGImage(frame, from: frame.extent) else { return }
        reading = true
        let nonce = readID
        // Keep a single portrait frame on this device. Never transmit or save it.
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let request = VNRecognizeTextRequest()
            request.recognitionLevel = .accurate
            request.recognitionLanguages = ["en-US"]
            let reader = VNImageRequestHandler(cgImage: snapshot, orientation: .right, options: [:])
            try? reader.perform([request])
            let text = (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }.joined(separator: " ")
            DispatchQueue.main.async { [weak self] in
                guard let self, self.readID == nonce else { return }
                self.reading = false
                self.query = text
                self.scanNote = text.isEmpty ? "No text found. Try a closer view in good light." : "Confirm the label. This identifies words, not the contents."
            }
        }
    }
}

enum BenchTool:String {
    case free = "Hands", edit = "Build", move = "Move", pull = "Pull"
    /// The older single-purpose tools, still available from the settings sheet.
    static let precision:[BenchTool] = [.edit,.move,.pull]
    var places:Bool { self == .free || self == .edit }
}
struct Layers: Equatable {
    var temperature = 0.0
    var stress = true
    var polarity = false, pairs = false, hydrogen = true, resonance = true, steric = true
}
struct Tension {
    let name:String
    let energy:Int?
    var progress:Double
}

extension Lab {
    var benchTitle:String {
        let ids = bench.focus
        if ids.isEmpty && !bench.sites.isEmpty { return "Select an atom" }
        return bench.label(ids,catalog)
    }
    var benchSubtitle:String {
        let ids = bench.focus
        if ids.isEmpty { return "SANDBOX" }
        return bench.formula(ids) + "   ·   " + String(bench.parts.count) + " MODEL" + (bench.parts.count == 1 ? "" : "S")
    }
    var hint:String {
        switch tool {
        case .free:
            // Three short prompts, each retired by doing the thing once.
            if bench.sites.isEmpty { return "Drag an atom up here" }
            switch coach {
            case 0: return "Drag an atom onto the molecule"
            case 1: return "Hold an atom, then pull it away"
            case 2: return bench.parts.count > 1 ? "Drag the loose atom back" : ""
            default: return ""
            }
        case .edit:
            if bench.sites.isEmpty { return "Tap an element or drag one onto the stage" }
            if let i = bench.selected,let s = bench.sites[i] {
                if layers.polarity { return "\(s.element)   χ \(String(format:"%.2f",s.chi))  ·  Pink attracts more electrons" }
                if bench.free(i) == 0 && bench.focus.allSatisfy({bench.free($0) == 0}) { return "Drag to move  ·  Tap ⓘ for real-world uses" }
                return "\(s.element)  ·  \(bench.free(i)) open  ·  Drag toward an open site"
            }
            return "Tap an atom first or drag in a new one"
        case .move: return bench.grouped ? "Drag to move all · Swipe empty space to spin" : "Drag one model · Swipe empty space to spin"
        case .pull:
            if let i = bench.selected, let site = bench.sites[i], !bench.neighbors(i).isEmpty {
                return "Anchor  ·  " + site.element + "     Drag a neighbor outward"
            }
            return "Tap an anchor atom, then pull its neighbor"
        }
    }
    func update(_ g:Bench,flash:Bond? = nil) {
        let old = bench
        timeline.save(old)
        bench = g
        notice = ""
        partner = nil
        guard let b = flash else { scene.settle(); return }
        let energy = g.released(from:old)
        let before = Set(old.edges.map{[min($0.a,$0.b),max($0.a,$0.b)]})
        let fresh = g.edges.filter{!before.contains([min($0.a,$0.b),max($0.a,$0.b)])}
        scene.commitAssembly(b,energy:energy,fresh:fresh.isEmpty ? [b] : fresh)
        let key = g.sites[b.a]!.element + b.symbol + g.sites[b.b]!.element
        let text:String
        switch energy {
        case nil: text = key + "  ·  Bond formed"
        case let e? where e < 0: text = key + "  ·  needs ≈ \(-e) kJ/mol"
        case let e? where fresh.count > 1: text = "\(fresh.count) bonds  ·  ≈ \(e) kJ/mol released"
        case let e? where fresh.isEmpty: text = key + "  ·  ≈ \(e) kJ/mol more"
        case let e?: text = key + "  ·  ≈ \(e) kJ/mol average"
        }
        say(text,seconds:1.6)
    }
    /// Turning a model changes the view, not the chemistry, so it costs no undo.
    func turn(_ g:Bench,_ ids:[Int],_ q:simd_quatf,about c:Point3) {
        bench = g
        timeline.turn(ids,q,about:c)
        scene.settle()
    }
    func recenter(on ids:[Int]) {
        let c = bench.center(ids), d = Point3(-c.x,-c.y,isAR ? 0 : -c.z)
        bench.shift(Array(bench.sites.keys),d)
        timeline.shift(d)
        scene.settle()
    }
    func learned(_ step:Int) {
        guard coach == step else { return }
        coach = step+1
        UserDefaults.standard.set(coach,forKey:"coach")
    }
    func history(_ redo:Bool) {
        bench = timeline.travel(bench,redo:redo)
        notice = ""
        chosen = nil
        partner = nil
        senses.play(.tick)
        scene.settle()
    }
    /// The tapped bond with its current order, while both ends still exist.
    var picked:Bond? { chosen.flatMap{bench.edge($0.a,$0.b)} }
    /// Two atoms tapped in turn on separate pieces can be joined from the card.
    var joinable:(Int,Int)? {
        guard picked == nil,let i = partner,let j = bench.selected,i != j,
              bench.sites[i] != nil,bench.free(i) > 0,bench.free(j) > 0,
              !bench.fragment(i).contains(j) else { return nil }
        return (i,j)
    }
    func inspect(atom:Int?,bond:Bond? = nil) {
        if atom == nil && showElements { showElements = false; return }
        let previous = bench.selected
        chosen = atom == nil ? bond : nil
        bench.selected = atom ?? bond?.a
        partner = atom != nil && previous != atom ? previous : nil
        notice = ""
        if bench.selected != nil { senses.play(.tick) }
        scene.settle()
    }
    func bind(_ i:Int,_ j:Int,order:Int) {
        var g = bench
        guard g.attach(i,j,order:order) else {
            senses.play(.reject)
            say("No room for that bond")
            return
        }
        update(g,flash:g.edges.last)
    }
    func select(_ id:Int?) {
        bench.selected = id
        chosen = nil
        partner = nil
        notice = ""
        scene.settle()
    }
    func join(_ i:Int,_ j:Int) {
        var g = bench
        guard g.attach(i,j,order:order) else {
            say("Check open valences or change bond order.")
            return
        }
        update(g,flash:g.edges.last)
    }
    func pick(_ id:Int?) {
        guard let id else { select(nil); return }
        if tool == .edit, let prev = bench.selected, prev != id,
           bench.edge(prev,id)?.order != order,
           (bench.edge(prev,id) != nil || !bench.fragment(prev).contains(id) ||
            (bench.free(prev) >= order && bench.free(id) >= order)) {
            join(prev,id)
        } else { select(bench.selected == id && tool == .edit ? nil : id) }
    }
    func addElement(_ e:String,point:Point3? = nil,target:Int? = nil) {
        var g = bench
        if g.sites.count >= Bench.limit { say("64 atoms on this workbench. Remove a model first."); return }
        if tool != .free { tool = .edit }
        if let i = target ?? (point == nil ? g.selected : nil) {
            guard g.append(e,to:i,order:order) else { say("No room for this bond. Select another atom or lower the order."); return }
            update(g,flash:g.edges.last)
        } else {
            g.insert(e,at:point ?? g.vacantSpot())
            update(g)
        }
    }
    func fillHydrogen() {
        var g = bench
        guard g.fill() else { say("No open bonds or too many atoms."); return }
        update(g,flash:g.edges.last)
    }
    func addSample(_ index:Int) {
        var g = bench
        let p = g.vacantSpot()
        guard g.addModel(catalog[index],at:p) else { say("Workbench capacity is 64 atoms."); panel = nil; return }
        panel = nil
        if tool != .free { tool = .move }
        update(g)
    }
    func demo(_ kind:Int) {
        var g = Bench()
        showElements = false
        layers = Layers()
        switch kind {
        case 0: g = .starter
        case 1:
            _ = g.addModel(catalog[7],at:[0,2,0])
            _ = g.addModel(catalog[8],at:[0,-2,0])
        case 2:
            for x:Float in [-1.45,1.45] {
                let i = g.insert("O",at:[x,0,0])!
                for dy:Float in [0,1] {
                    let j = g.insert("H",at:[x+(dy == 0 ? 0.96 : -0.24),dy*0.93,0])!
                    g.edges.append(Bond(a:i,b:j,order:1))
                }
                g.selected = i
            }
            layers.pairs = true
        case 3:
            _ = g.addModel(catalog[10],at:.zero)
            layers.pairs = true
        case 6:
            _ = g.addModel(catalog[2],at:.zero)
        case 7:
            _ = g.addModel(catalog[9],at:.zero)
        case 4:
            _ = g.addModel(catalog[0],at:[-2.35,0,0])
            _ = g.addModel(catalog[3],at:[2.35,0,0])
        default: break
        }
        panel = nil
        if tool != .free { tool = kind >= 6 ? .pull : (kind == 0 || g.sites.isEmpty ? .edit : .move) }
        order = 1
        chosen = nil
        update(g)
        scene.render(reset:true)
        if tool == .free && kind >= 6 { say("Hold the outer atom, then pull it away",seconds:4) }
    }
    func copyModel() {
        var g = bench
        if g.duplicate() { if tool != .free { tool = .move }; update(g) } else { say("Select a smaller model to copy.") }
    }
    func deleteSelection(whole:Bool) {
        guard let i = bench.selected else { return }
        var g = bench
        g.remove(whole ? g.focus : [i])
        update(g)
    }
}

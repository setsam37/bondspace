import SwiftUI
import UIKit

@main
struct BondspaceApp: App {
    @StateObject private var lab = Lab()
    @Environment(\.scenePhase) private var lifecycle

    var body: some Scene {
        WindowGroup {
            LabView(lab: lab)
                .tint(.indigoBlue)
                .preferredColorScheme(.light)
                .onChange(of: lifecycle) { _, state in
                    if state == .background && lab.isAR { lab.scene.view?.session.pause() }
                    if state == .active {
                        lab.senses.warm()
                        if lab.isAR { lab.scene.resume() }
                    }
                }
        }
    }
}

extension Color {
    static let indigoBlue = Color(red:0.12,green:0.32,blue:0.92)
    static let ink = Color(red:0.065,green:0.12,blue:0.23)
}

struct MainButton: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.subheadline.bold()).foregroundStyle(.white)
            .frame(maxWidth:.infinity,minHeight:46)
            .background(Color.indigoBlue.opacity(configuration.isPressed ? 0.7 : 1), in: RoundedRectangle(cornerRadius:15))
    }
}

struct LabView: View {
    @ObservedObject var lab: Lab
    private var molecule: Structure { lab.structure }

    private var floating:Bool { lab.mode == .sandbox && lab.active && lab.tool == .free }

    var body: some View {
        VStack(spacing:0) {
            ZStack {
                Stage(lab:lab,ar:lab.isAR).id(lab.isAR).ignoresSafeArea(.container,edges:.top)
                if lab.isAR && !lab.planted {
                    Image(systemName:"scope").font(.system(size:42,weight:.thin))
                        .foregroundStyle(lab.ready ? Color.mint : Color.white)
                        .shadow(radius:2).allowsHitTesting(false)
                }
                VStack(spacing:9) {
                    if lab.mode == .puzzles { PuzzleHeader(lab:lab) }
                    else if lab.mode == .story { StoryHeader(lab:lab) }
                    else if lab.mode == .counter { ShopHeader(lab:lab) }
                    else { topBar }
                    Spacer(minLength:0)
                    message
                    if lab.mode == .puzzles && lab.active { PuzzleBar(lab:lab) }
                    if lab.mode == .story && lab.active { StoryBar(lab:lab) }
                    if lab.mode == .counter && lab.active { ShopBar(lab:lab) }
                    if floating { HandsBar(lab:lab) }
                }.padding(.horizontal,12).padding(.top,4).padding(.bottom,8)
                if lab.mode == .story, let page = lab.tale.page { ComicPage(lab:lab,page:page) }
                if lab.mode == .counter && lab.covered { ShopScreen(lab:lab) }
            }.frame(maxWidth:.infinity,maxHeight:.infinity)
            VStack(spacing:10) {
                if lab.covered { EmptyView() }
                else if !lab.active {
                    Button { lab.scene.place() } label: {
                        Label(lab.ready ? "Place on table" : "Looking for a surface",systemImage:"viewfinder")
                    }.buttonStyle(MainButton()).disabled(!lab.ready).opacity(lab.ready ? 1 : 0.55)
                } else {
                    switch lab.mode {
                    case .puzzles,.story,.counter: EmptyView()
                    case .sandbox: if lab.tool != .free { BenchBar(lab:lab) }
                    case .explore: explore
                    case .build: build
                    case .react:
                        ReactionControls(lab:lab)
                        if lab.carbonQuiz { reaction }
                    }
                }
                tabs
            }.padding(.horizontal,14).padding(.top,floating ? 3 : 10).padding(.bottom,2)
        }
        .background(Color.white).foregroundStyle(Color.ink)
        .onChange(of: lab.layers) { _,_ in if lab.mode == .sandbox { lab.scene.settle() } }
        .onChange(of: lab.tool) { _,_ in
            lab.scene.cancelAtom()
            lab.scene.cancelPull()
            lab.notice = ""
            lab.showElements = false
            lab.chosen = nil
        }
        .sheet(isPresented:$lab.pickingRound) { PuzzlePicker(lab:lab) }
        .sheet(item:$lab.panel) { panel in
            DetailSheet(lab:lab,panel:panel)
        }
    }

    private var reactionTitle: String {
        if lab.carbonQuiz { return lab.phase == .products ? "Carbon dioxide" : "Follow the carbon" }
        return lab.trial.recipe.energy < 0 ? "Exothermic" : "Endothermic"
    }

    private var topBar: some View {
        HStack(alignment:.top,spacing:8) {
            Button { lab.panel = .info } label: {
                VStack(alignment:.leading,spacing:2) {
                    Text(lab.mode == .sandbox ? lab.benchSubtitle : lab.mode == .react ? (lab.carbonQuiz ? "VINEGAR + BAKING SODA" : "REACTION LAB") : lab.mode == .build ? "GUIDED BUILD" : molecule.source.uppercased())
                        .tracking(0.9).font(.caption2.bold()).foregroundStyle(Color.indigoBlue)
                    HStack(spacing:6) {
                        Text(lab.mode == .sandbox ? lab.benchTitle : lab.mode == .react ? reactionTitle : molecule.name)
                            .font(.headline).lineLimit(1).minimumScaleFactor(0.7)
                        Image(systemName:"info.circle").font(.footnote)
                    }
                }.foregroundStyle(Color.ink).padding(.horizontal,13).padding(.vertical,8)
                    .background(.regularMaterial,in:RoundedRectangle(cornerRadius:16))
            }
            Spacer(minLength:0)
            VStack(spacing:8) {
                HStack(spacing:8) {
                    RoundButton(icon:"text.viewfinder",label:"Read product label",action:lab.openScan)
                    Button(action: lab.toggleAR) {
                        Label(lab.isAR ? "3D" : "AR", systemImage:lab.isAR ? "cube" : "arkit")
                            .font(.subheadline.bold()).foregroundStyle(.white)
                            .padding(.horizontal,13).frame(height:42)
                            .background(Color.indigoBlue,in: Capsule())
                    }.accessibilityLabel(lab.isAR ? "Leave AR" : "Start AR")
                }
                if lab.active && lab.phase != .tracing {
                    HStack {
                        Spacer(minLength:0)
                        VStack(spacing:8) {
                            if floating {
                                RoundButton(icon:"arrow.uturn.backward",label:"Undo") { lab.history(false) }
                                    .disabled(lab.timeline.past.isEmpty)
                                RoundButton(icon:"arrow.uturn.forward",label:"Redo") { lab.history(true) }
                                    .disabled(lab.timeline.future.isEmpty)
                                RoundButton(icon:"slider.horizontal.3",label:"Models and settings") { lab.panel = .bench }
                            }
                            if lab.isAR || !floating {
                                RoundButton(icon:lab.isAR ? "viewfinder" : "arrow.counterclockwise",
                                            label:lab.isAR ? "Place again" : "Reset view") { lab.scene.relocate() }
                            }
                        }
                    }
                }
            }.fixedSize(horizontal:true,vertical:false)
        }
    }

    @ViewBuilder private var message: some View {
        if let stretch = lab.tension, lab.editing {
            PullPlot(tension:stretch).allowsHitTesting(false)
        } else {
            let text = !lab.notice.isEmpty ? lab.notice
                : !lab.active ? (lab.ready ? "Table found · Tap to place" : "Move slowly over a well-lit table")
                : lab.mode == .sandbox ? lab.hint
                : lab.experimenting && lab.phase == .question ? "Tap an atom to follow it"
                : lab.mode == .explore ? "Drag to rotate · Pinch to zoom · Tap an atom" : ""
            if !text.isEmpty {
                Text(text).font(.caption.weight(.semibold)).multilineTextAlignment(.center)
                    .foregroundStyle(.white).padding(.horizontal,14).padding(.vertical,9)
                    .background(Color.ink.opacity(0.85),in:RoundedRectangle(cornerRadius:17)).allowsHitTesting(false)
            }
        }
    }

    private var tabs: some View {
        HStack(spacing:4) {
            ForEach(Mode.tabs,id:\.self) { option in
                let selected = option == lab.mode || (option == .story && lab.mode == .counter)
                Button { if !selected { lab.choose(option == .story ? lab.lastGame : option) } } label: {
                    VStack(spacing:2) { Image(systemName:option.icon).font(.callout); Text(option.title).font(.caption2.bold()) }
                        .lineLimit(1).minimumScaleFactor(0.72)
                        .frame(maxWidth:.infinity,minHeight:44)
                        .foregroundStyle(selected ? Color.indigoBlue : Color.secondary)
                        .background(selected ? Color.indigoBlue.opacity(0.10) : Color.clear,in:RoundedRectangle(cornerRadius:13))
                }.accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
    }

    var explore: some View {
        VStack(spacing:12) {
            HStack {
                Text(molecule.formula).font(.title2.weight(.semibold))
                Spacer()
                Button { lab.panel = .models } label: {
                    Label("All molecules",systemImage:"square.grid.2x2").font(.subheadline.weight(.semibold))
                }
            }
            ScrollView(.horizontal,showsIndicators:false) {
                HStack(spacing:8) {
                    ForEach(Structure.samples,id:\.self) { i in
                        let selected = i == lab.id
                        Button { lab.choose(.explore,i) } label: {
                            VStack(spacing:6) {
                                Image(systemName:["drop","leaf","water.waves","shippingbox","cup.and.saucer"][i]).font(.title3)
                                Text(lab.catalog[i].source).font(.caption.bold())
                            }.frame(minWidth:74,minHeight:64).padding(.horizontal,6)
                                .background(selected ? Color.indigoBlue : Color(white:0.96),in: RoundedRectangle(cornerRadius:15))
                                .foregroundStyle(selected ? Color.white : Color.ink)
                        }
                    }
                }
            }
        }
    }

    var build: some View {
        VStack(spacing:10) {
            HStack {
                Button { lab.panel = .notebook } label: { Label("Type a molecule",systemImage:"magnifyingglass") }
                Spacer()
                Text("\(lab.count) / \(molecule.atoms.count) atoms").monospacedDigit()
            }.font(.subheadline.weight(.semibold))
            ProgressView(value:Double(lab.count),total:Double(molecule.atoms.count))
            if let next = lab.next {
                Text("Step \(lab.count). " + molecule.step(next.b)).font(.subheadline)
            } else {
                Text("Complete · \(molecule.formula)").font(.subheadline.bold())
            }
            HStack {
                Button { lab.undo() } label: { Image(systemName:"arrow.uturn.backward").frame(width:45,height:45) }
                    .disabled(lab.count == 1).accessibilityLabel("Undo last atom")
                if lab.next != nil {
                    Button("Add " + molecule.atoms[lab.count].title.lowercased(),action:lab.addAtom).buttonStyle(MainButton())
                } else {
                    Button { lab.restartBuild() } label: { Image(systemName:"arrow.counterclockwise").frame(width:45,height:45) }.accessibilityLabel("Start over")
                    Button("Play with it in Sandbox",action:lab.keepBuild).buttonStyle(MainButton())
                }
            }
        }
    }

    @ViewBuilder var reaction: some View {
        switch lab.phase {
        case .question:
            VStack(spacing:12) {
                Text("Which ingredient supplies the carbon in the CO₂ bubbles?").font(.headline).multilineTextAlignment(.center)
                Text("Tap a gold atom or choose below.").font(.footnote).foregroundStyle(.secondary)
                HStack {
                    Button("Vinegar") { lab.answer(false) }.buttonStyle(MainButton())
                    Button("Baking soda") { lab.answer(true) }.buttonStyle(MainButton())
                }
            }
        case .tracing:
            Text("The bicarbonate carbon becomes part of CO₂.").font(.headline).padding(.vertical,18)
        case .products:
            VStack(spacing:7) {
                HStack {
                    Text("\(lab.mix.yieldCount) CO₂  ·  \(lab.mix.yieldCount) H₂O  ·  \(lab.mix.yieldCount) acetate").bold()
                    Spacer()
                    Button("Replay") { lab.choose(.react) }
                }
                Text(lab.mix.remainder).font(.subheadline).frame(maxWidth:.infinity,alignment:.leading)
                Stepper("Acetic acid     \(lab.mix.acid)",value:$lab.mix.acid,in:1...8)
                Stepper("Bicarbonate   \(lab.mix.bicarbonate)",value:$lab.mix.bicarbonate,in:1...8)
            }.font(.subheadline)
        }
    }
}

struct DetailSheet: View {
    @ObservedObject var lab: Lab
    let panel: Panel
    @Environment(\.dismiss) private var dismiss
    private var title: String {
        switch panel {
        case .balance: return "Balance the equation"
        case .conditions: return "Reaction conditions"
        case .bench: return "Workbench"
        case .models: return "Molecules"
        case .notebook: return "Notebook"
        case .scan: return "Scan label"
        case .info: return lab.mode == .sandbox ? "Molecule notes" : "Lab notes"
        }
    }

    var body: some View {
        NavigationStack {
            List {
                switch panel {
                case .balance:
                    BalancePanel(lab:lab)
                case .conditions:
                    ConditionsPanel(lab:lab)
                case .bench:
                    BenchSettings(lab:lab)
                case .info:
                    if lab.mode == .sandbox {
                        StructureNotes(lab:lab)
                        if lab.tool == .free || lab.tool == .pull {
                            Section("Stretching a bond") {
                                Text("Hold an atom until you feel a tap, then pull it away from its neighbor. Let go early and it springs back. Keep pulling and the bond snaps while you are still holding it. Undo restores the original molecule.")
                                Text("Hold the stretch to see neighboring bonds bend. Teal through red indicates greater distortion. Cyan rings mark motion and the contracting rings represent energy you supply. Haptic resistance rises and then fades.")
                                Text("Electron markers are set under the sliders. For a neutral single bond, Split pair shows one electron at each end (homolysis). Pair to anchor or Pair to finger sends both to one end (heterolysis). The signs and dots are temporary illustrations. Editing continues with open valences.")
                                Text("This slowed spring model uses relative atomic masses and approximate stiffness. It does not predict cleavage products, rates or charges. The graph shows a reference energy scale against normalized pull distance.")
                            }
                        }
                        Section("Sandbox") {
                            Text("Drag an atom from the tray toward the molecule. Steer it toward a dashed circle to choose a bond direction, then release. Return to the tray to cancel. A full atom pushes it away.")
                            Text("Drag a molecule to move it. Swipe empty space or twist with two fingers to turn it, and pinch to resize. Turning never uses an undo step. Tap twice to center a molecule. Hold empty space for more elements.")
                            Text("Tap an atom for its details. Tap a bond to change its order. After a break, tap an open atom on each piece to join them again.")
                            Text("The separate Build, Move and Pull tools are under the sliders.")
                        }
                        Section("Scope") {
                            Text("This sketcher uses common valences and approximate shapes. Unsatisfied valences are open sites. Names cover selected small molecules. A valid sketch does not establish stability or predict a reaction.")
                            Text("Bond bursts and haptics compare approximate average bond energies. They do not measure heat or predict the energy of a specific reaction. Changing C–C to C=C counts only the difference between the two averages, about 267 kJ/mol.")
                        }
                    } else if lab.experimenting {
                        ReactionNotes(trial:lab.trial)
                    } else if lab.mode == .react {
                        Section("Net ionic equation") {
                            Text("CH₃COOH + HCO₃⁻ → CH₃COO⁻ + H₂O + CO₂").font(.headline)
                            Text("The gas comes from bicarbonate. Both carbons in acetic acid stay in the acetate ion. Sodium is a spectator ion.")
                            Text("One set of models shows a single reaction. Steppers count total particles. The highlighted path tracks a carbon atom, not the reaction mechanism.")
                        }
                    } else {
                        Section(lab.structure.formula) { Text(lab.structure.fact) }
                        Section("Model key") {
                            Text("Dark blue is carbon, white is hydrogen, red is oxygen and bright blue is nitrogen. Tap any atom to check.")
                            Text("Positions are approximate. The cyan sphere is the next atom in a guided build. Stronger bonds produce wider, longer bursts. Compare one amber ring for C–C with two coral rings for C=C and three blue rings for C=O. These cues illustrate average bond strength, not measured heat.")
                        }
                    }
                    Section("Spatial controls") {
                        Text("Start AR, find a horizontal surface and tap to place. Walk around the model, drag to spin or pinch to resize. Use the viewfinder to move it to another surface.")
                    }
                case .notebook: NotebookPanel(lab:lab)
                case .models:
                    let choices = lab.mode == .build ? Structure.builds : Array(0...8)
                    ForEach(choices,id:\.self) { i in
                        Button { lab.choose(lab.mode,i) } label: {
                            HStack {
                                Text(lab.catalog[i].name).foregroundStyle(Color.ink)
                                Spacer()
                                Text(lab.catalog[i].formula).foregroundStyle(.secondary)
                                if lab.id == i { Image(systemName:"checkmark") }
                            }
                        }
                    }
                case .scan:
                    Section("Product label") {
                        Text(lab.scanNote).font(.subheadline)
                        if lab.reading { ProgressView("Reading on iPhone…") }
                        TextField("e.g. White vinegar",text:$lab.query,axis:.vertical).lineLimit(1...3).disabled(lab.reading)
                        if lab.isAR { Button("Read current frame again",action:lab.openScan).disabled(lab.reading) }
                    }
                    let matches = Structure.matches(lab.query)
                    Section("Confirm a component") {
                        if matches.isEmpty {
                            Text("Try vinegar, lemon, water, baking soda or coffee.").foregroundStyle(.secondary)
                        }
                        ForEach(matches,id:\.self) { i in
                            Button(lab.catalog[i].source + " · " + lab.catalog[i].name) { lab.choose(.explore,i) }
                        }
                    }
                }
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement:.confirmationAction) { Button("Done") { dismiss() } } }
        }.presentationDetents(panel == .conditions || panel == .balance ? [.large] : [.medium,.large])
            .onDisappear {
                if panel == .conditions && lab.experimenting { lab.scene.render() }
            }
    }
}

struct BenchBar: View {
    @ObservedObject var lab:Lab
    var body:some View {
        VStack(spacing:8) {
            HStack(spacing:6) {
                Picker("Tool",selection:$lab.tool) {
                    ForEach(BenchTool.precision,id:\.self) { Text($0.rawValue).tag($0) }
                }.pickerStyle(.segmented)
                Button { lab.history(false) } label: {
                    Image(systemName:"arrow.uturn.backward").frame(width:32,height:36)
                }.disabled(lab.timeline.past.isEmpty).accessibilityLabel("Undo")
                Button { lab.history(true) } label: {
                    Image(systemName:"arrow.uturn.forward").frame(width:32,height:36)
                }.disabled(lab.timeline.future.isEmpty).accessibilityLabel("Redo")
                Button { lab.panel = .bench } label: {
                    Image(systemName:"slider.horizontal.3").frame(width:36,height:36)
                        .background(Color.indigoBlue.opacity(0.09),in:Circle())
                }.accessibilityLabel("Models and layers")
            }
            switch lab.tool {
            case .free: EmptyView()
            case .edit:
                if lab.showElements { ElementTray(lab:lab) }
                HStack(spacing:5) {
                    ForEach(["C","O","H","N","Cl"],id:\.self) { e in
                        AtomTile(lab:lab,element:e)
                    }
                    Button { lab.showElements.toggle() } label: {
                        Image(systemName:lab.showElements ? "xmark" : "square.grid.3x3.fill")
                            .frame(width:40,height:40).background(Color(white:0.95),in:RoundedRectangle(cornerRadius:13))
                    }.accessibilityLabel("Element table and editing tools")
                }.padding(5).background(Color.ink.opacity(0.055),in:RoundedRectangle(cornerRadius:16))
                HStack(spacing:8) {
                    Picker("Order",selection:$lab.order) {
                        Text("Single").tag(1)
                        Text("Double").tag(2)
                        Text("Triple").tag(3)
                    }.pickerStyle(.segmented)
                    Button("Fill H",action:lab.fillHydrogen).font(.subheadline.bold()).buttonStyle(.borderedProminent)
                        .disabled(lab.bench.selected == nil)
                }
            case .move:
                HStack {
                    Button { lab.copyModel() } label: { Label("Copy",systemImage:"plus.square.on.square") }
                        .disabled(lab.bench.selected == nil)
                    Spacer()
                    Button(lab.bench.grouped ? "Ungroup" : "Group all") {
                        var g = lab.bench
                        g.grouped.toggle()
                        lab.update(g)
                    }.disabled(lab.bench.parts.count < 2)
                    Spacer()
                    Button(role:.destructive) {lab.deleteSelection(whole:true)} label: {Image(systemName:"trash")}
                        .accessibilityLabel("Remove model")
                }.font(.subheadline.bold()).buttonStyle(.bordered)
                Button("Add models & compare isomers") { lab.panel = .bench }.font(.subheadline.bold()).frame(height:32)
            case .pull:
                HStack {
                    Menu {
                        Picker("Electron pair",selection:$lab.electrons) {
                            ForEach(ElectronPath.allCases,id:\.self) { choice in
                                Text(choice.rawValue).tag(choice)
                            }
                        }
                    } label: {
                        Label(lab.electrons.rawValue,systemImage:"circle.grid.2x1.fill")
                    }
                    Spacer()
                    Button { lab.layers.stress.toggle() } label: {
                        Label("Strain",systemImage:lab.layers.stress ? "waveform.circle.fill" : "waveform.circle")
                    }.tint(lab.layers.stress ? Color.indigoBlue : Color.secondary)
                }.font(.subheadline.bold()).buttonStyle(.bordered)
                HStack {
                    Button("Try O–H") { lab.demo(6) }
                    Button("Try C=O") { lab.demo(7) }
                    Spacer()
                    Text("Let go early to rebound").font(.caption).foregroundStyle(.secondary)
                }.font(.caption.bold()).buttonStyle(.bordered)
            }
        }
    }
}

struct PullPlot:View {
    let tension:Tension
    var body:some View {
        VStack(spacing:3) {
            HStack {
                Text(tension.name + "  ·  Potential energy")
                Spacer()
                Text(tension.energy.map{"≈ \($0) kJ/mol"} ?? "Relative")
            }.font(.caption.bold())
            Canvas { ctx,size in
                func point(_ x:Double) -> CGPoint {
                    CGPoint(x:size.width*x,y:size.height*(1-Bond.potential(x)))
                }
                var line = Path()
                for n in 0...100 {
                    let p = point(Double(n)/100)
                    if n == 0 { line.move(to:p) } else { line.addLine(to:p) }
                }
                ctx.stroke(line,with:.color(.white.opacity(0.35)),lineWidth:3)
                let a = point(tension.progress)
                ctx.clip(to:Path(CGRect(x:0,y:0,width:a.x,height:size.height)))
                ctx.stroke(line,with:.color(.mint),lineWidth:4)
                ctx.fill(Path(ellipseIn:CGRect(x:a.x-8,y:a.y-5,width:8,height:10)),with:.color(.white))
            }.frame(height:40)
            HStack {
                Text("Stretch   \(Int(tension.progress*100))%")
                Spacer()
                Text("Resistance")
                ProgressView(value:Double(Bond.resistance(Float(tension.progress))),total:1)
                    .tint(.orange).frame(width:66)
            }.font(.caption.monospacedDigit())
        }.padding(12).background(Color.ink.opacity(0.94),in:RoundedRectangle(cornerRadius:16)).foregroundStyle(.white)
    }
}

struct BenchSettings:View {
    @ObservedObject var lab:Lab
    var body:some View {
        Group {
            Section("Set up the table · replaces current models") {
                ForEach(0..<6,id:\.self) { i in
                    Button(["Finish ethanol","Compare cis and trans but-2-ene","Hydrogen bonds in water","Acetate resonance","Vinegar + bicarbonate","Empty workbench"][i]) { lab.demo(i) }
                }
            }
            Section("Isomer lab · replaces current models") {
                ForEach(["Ethanol","Acetone","1-Propanol","Butane","Acetic acid","Propanoic acid","Butanoic acid"],id:\.self) { name in
                    Button(name) {
                        if let record = Compound.named(name) {
                            lab.panel = nil
                            lab.chosen = nil
                            lab.tool = .free
                            lab.update(record.model)
                            lab.scene.render(reset:true)
                            lab.say("Tap the name to compare isomers")
                        }
                    }
                }
            }
            Section("Touch and sound") {
                Toggle("Haptics",isOn:Binding(get:{lab.senses.haptics},set:{lab.senses.haptics = $0; lab.objectWillChange.send()}))
                Toggle("Sound",isOn:Binding(get:{lab.senses.sound},set:{lab.senses.sound = $0; lab.objectWillChange.send()}))
            }
            Section("Stretching bonds") {
                Picker("Electron pair",selection:$lab.electrons) {
                    ForEach(ElectronPath.allCases,id:\.self) { Text($0.rawValue).tag($0) }
                }
                Toggle("Strain colors",isOn:$lab.layers.stress)
                Button("Try O–H in water") { lab.demo(6) }
                Button("Try C=O in carbon dioxide") { lab.demo(7) }
            }
            Section("Tools") {
                Picker("Controls",selection:$lab.tool) {
                    Text("Hands").tag(BenchTool.free)
                    ForEach(BenchTool.precision,id:\.self) { Text($0.rawValue).tag($0) }
                }
                Text("Hands does everything with one set of gestures. The others do one job at a time.").font(.caption)
            }
            Section("Display layers") {
                Toggle("Bond polarity",isOn:$lab.layers.polarity)
                Text("Pink marks the more electronegative side overall, teal the other side. Tap an atom in Build for its Pauling value.").font(.caption)
                Toggle("Lone pairs · violet dots",isOn:$lab.layers.pairs)
                Toggle("Hydrogen bonds · teal dots",isOn:$lab.layers.hydrogen)
                Toggle("Carboxylate resonance · purple dashes",isOn:$lab.layers.resonance)
                Toggle("Resist overlapping models",isOn:$lab.layers.steric)
                HStack { Text("Thermal motion"); Spacer(); Text(lab.layers.temperature,format:.percent.precision(.fractionLength(0))) }
                Slider(value:$lab.layers.temperature,in:0...1)
                Text("Motion, electron pairs and contacts are schematic. Water contacts depend on alignment and distance. Molecules always move a little. This slider makes them move more.").font(.caption)
            }
            Section("Add a molecule") {
                ForEach(lab.catalog) { m in
                    Button { lab.addSample(m.id) } label: { HStack {Text(m.name); Spacer(); Text(m.formula).foregroundStyle(.secondary)} }
                }
            }
        }
    }
}


struct ElementTray: View {
    @ObservedObject var lab:Lab
    var body:some View {
        HStack(spacing:5) {
            ForEach(["F","Br","I","S"],id:\.self) { e in AtomTile(lab:lab,element:e) }
            Menu {
                Button("Deselect") { lab.select(nil) }
                Button("Delete atom",role:.destructive) { lab.deleteSelection(whole:false) }
                    .disabled(lab.bench.selected == nil)
                Button("Clear workbench",role:.destructive) { lab.demo(5) }
            } label: {
                Image(systemName:"ellipsis").frame(width:40,height:40)
            }.accessibilityLabel("Edit workbench")
        }.padding(.horizontal,5)
    }
}

struct AtomTile: View {
    let lab:Lab
    let element:String
    var bare = false
    private var color:Color {
        ["C":Color.ink,"O":.red,"H":Color(white:0.91),"N":.indigoBlue,"Cl":.green,"Br":.brown,
         "F":.mint,"I":.purple,"S":.yellow][element] ?? .gray
    }
    var body:some View {
        let size:CGFloat = bare ? 40 : 33
        ZStack {
            if !bare { RoundedRectangle(cornerRadius:12).fill(.white) }
            Circle().fill(RadialGradient(colors:[color.opacity(0.52),color,color.opacity(0.86)],
                                         center:UnitPoint(x:0.32,y:0.22),startRadius:0,endRadius:size*0.88))
                .frame(width:size,height:size)
                .background(Circle().fill(.white))
                .shadow(color:.black.opacity(bare ? 0.24 : 0),radius:3,y:2)
            Text(element).font(.system(size:16,weight:.bold,design:.rounded))
                .foregroundStyle(["H","S","F"].contains(element) ? Color.ink : .white)
                .shadow(color:.black.opacity(0.16),radius:1)
        }.frame(maxWidth:.infinity).frame(height:bare ? 48 : 42)
            .overlay(AtomTouch(lab:lab,element:element))
            .accessibilityElement(children:.ignore).accessibilityLabel("Add \(element)")
            .accessibilityAddTraits(.isButton).accessibilityAction {lab.addElement(element)}
    }
}

struct RoundButton: View {
    let icon:String
    let label:String
    let action:()->Void
    @Environment(\.isEnabled) private var enabled
    init(icon:String,label:String,action:@escaping ()->Void) {
        self.icon = icon
        self.label = label
        self.action = action
    }
    var body: some View {
        Button(action:action) {
            Image(systemName:icon).font(.body.weight(.semibold)).frame(width:42,height:42)
                .foregroundStyle(enabled ? Color.indigoBlue : Color.secondary.opacity(0.5))
                .background(.regularMaterial,in:Circle())
        }.accessibilityLabel(label)
    }
}

// MARK: - Floating controls
struct HandsBar: View {
    @ObservedObject var lab:Lab
    private let orders = ["minus","equal","line.3.horizontal"]
    var body: some View {
        VStack(spacing:8) {
            if lab.tension == nil && !lab.showElements {
                if let b = lab.picked { BondCard(lab:lab,bond:b) }
                else if let i = lab.bench.selected,lab.bench.sites[i] != nil { AtomCard(lab:lab,id:i) }
            }
            VStack(spacing:4) {
                if lab.showElements { PeriodicTray(lab:lab) }
                HStack(spacing:2) {
                    ForEach(["C","H","O","N","Cl"],id:\.self) { AtomTile(lab:lab,element:$0,bare:true) }
                    Button { lab.order = lab.order%3+1; lab.senses.play(.tick) } label: {
                        Image(systemName:orders[lab.order-1]).font(.body.bold()).frame(width:40,height:46)
                    }.accessibilityLabel("New bonds").accessibilityValue(["Single","Double","Triple"][lab.order-1])
                    Button { lab.showElements.toggle() } label: {
                        Image(systemName:lab.showElements ? "chevron.down" : "chevron.up").font(.body.bold()).frame(width:36,height:46)
                    }.accessibilityLabel(lab.showElements ? "Fewer elements" : "More elements")
                }
            }.padding(.horizontal,8).padding(.vertical,4)
                .background(.ultraThinMaterial,in:RoundedRectangle(cornerRadius:26))
                .overlay(RoundedRectangle(cornerRadius:26).strokeBorder(.white.opacity(0.7)))
                .background(GeometryReader { area in
                    Color.clear.onAppear { lab.trayTop = area.frame(in:.global).minY }
                        .onChange(of:area.frame(in:.global).minY) { _,y in lab.trayTop = y }
                })
        }.onDisappear { lab.trayTop = .infinity }
    }
}

struct PeriodicTray: View {
    let lab:Lab
    // Groups 14 to 17, with hydrogen set apart. Pale elements are for position only.
    private let rows = [["H","","",""],["C","N","O","F"],["Si","P","S","Cl"],["Ge","As","Se","Br"],["Sn","Sb","Te","I"]]
    var body: some View {
        VStack(spacing:0) {
            ForEach(rows,id:\.self) { row in
                HStack(spacing:2) {
                    ForEach(Array(row.enumerated()),id:\.offset) { _,e in
                        if Site.capacity[e] != nil { AtomTile(lab:lab,element:e,bare:true) }
                        else {
                            Text(e).font(.system(size:15,weight:.semibold,design:.rounded))
                                .foregroundStyle(Color.ink.opacity(0.24)).frame(maxWidth:.infinity).frame(height:48)
                                .accessibilityHidden(true)
                        }
                    }
                }
            }
        }
    }
}

struct AtomCard: View {
    @ObservedObject var lab:Lab
    let id:Int
    var body: some View {
        let g = lab.bench
        HStack(spacing:8) {
            if let site = g.sites[id] {
                VStack(alignment:.leading,spacing:1) {
                    Text(name(site)).font(.subheadline.bold())
                    Text(g.free(id) == 0 ? "Full  ·  χ \(String(format:"%.2f",site.chi))"
                         : "\(g.free(id)) open  ·  χ \(String(format:"%.2f",site.chi))")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            Spacer(minLength:4)
            if let (i,j) = lab.joinable {
                Button("Join \(g.sites[i]!.element)–\(g.sites[j]!.element)") { lab.bind(i,j,order:1) }
                    .buttonStyle(.borderedProminent)
            } else if lab.highlight != nil {
                Button("Clear rings") { lab.showGroup(nil) }.buttonStyle(.bordered)
            } else if g.focus.contains(where:{g.free($0) > 0}) {
                Button("Fill H",action:lab.fillHydrogen).buttonStyle(.borderedProminent)
            } else {
                Button("Discover") { lab.panel = .info }.buttonStyle(.borderedProminent)
            }
            Menu {
                Button("Copy molecule",systemImage:"plus.square.on.square",action:lab.copyModel)
                if g.parts.count > 1 {
                    Button(g.grouped ? "Move separately" : "Move together",systemImage:"square.on.square.dashed") {
                        var next = g
                        next.grouped.toggle()
                        lab.update(next)
                    }
                }
                Button("Delete atom",systemImage:"minus.circle",role:.destructive) { lab.deleteSelection(whole:false) }
                Button("Remove molecule",systemImage:"trash",role:.destructive) { lab.deleteSelection(whole:true) }
            } label: { Image(systemName:"ellipsis.circle").font(.title3).frame(width:40,height:40) }
                .accessibilityLabel("Molecule actions")
        }.font(.subheadline.bold()).padding(.leading,16).padding(.trailing,8).padding(.vertical,5)
            .background(.regularMaterial,in:RoundedRectangle(cornerRadius:20))
    }
    private func name(_ s:Site) -> String {
        ["F":"Fluorine","Cl":"Chlorine","Br":"Bromine","I":"Iodine","S":"Sulfur"][s.element] ?? s.atom.title
    }
}

struct BondCard: View {
    @ObservedObject var lab:Lab
    let bond:Bond
    var body: some View {
        let g = lab.bench
        HStack(spacing:10) {
            VStack(alignment:.leading,spacing:1) {
                Text((g.sites[bond.a]?.element ?? "")+bond.symbol+(g.sites[bond.b]?.element ?? "")).font(.subheadline.bold())
                Text(bond.reference(g).map{"≈ \($0) kJ/mol"} ?? "No reference").font(.caption).foregroundStyle(.secondary)
            }
            Spacer(minLength:4)
            ForEach(1...3,id:\.self) { n in
                let room = min(g.free(bond.a),g.free(bond.b))+bond.order >= n
                Button { lab.bind(bond.a,bond.b,order:n) } label: {
                    Image(systemName:["minus","equal","line.3.horizontal"][n-1]).font(.body.bold())
                        .frame(width:44,height:40)
                        .foregroundStyle(n == bond.order ? .white : room ? Color.indigoBlue : Color.secondary.opacity(0.4))
                        .background(n == bond.order ? Color.indigoBlue : Color.indigoBlue.opacity(0.08),in:RoundedRectangle(cornerRadius:12))
                }.disabled(!room || n == bond.order)
                    .accessibilityLabel(["Single bond","Double bond","Triple bond"][n-1])
            }
        }.padding(.leading,16).padding(.trailing,8).padding(.vertical,6)
            .background(.regularMaterial,in:RoundedRectangle(cornerRadius:20))
    }
}

// Keep the same touch as it crosses from SwiftUI into the AR view. UIKit
// performs window-to-view conversion, including the phone's safe area.
struct AtomTouch:UIViewRepresentable {
    let lab:Lab
    let element:String
    func makeUIView(context:Context) -> Surface { Surface() }
    func updateUIView(_ uiView:Surface,context:Context) {
        uiView.lab = lab
        uiView.element = element
        uiView.isExclusiveTouch = true
    }
    final class Surface:UIView {
        weak var lab:Lab?
        var element = ""
        private var start = CGPoint.zero
        private var dragging = false
        private var token: UIView?
        private func lift(_ p:CGPoint) {
            guard let window else { return }
            if token == nil {
                let ball = UIView(frame:CGRect(x:0,y:0,width:36,height:36))
                ball.isUserInteractionEnabled = false
                let fill = CAGradientLayer()
                let palette:[String:UIColor] = ["C":.darkGray,"H":.white,"O":.systemRed,"N":.systemBlue,"Cl":.systemGreen,"Br":.brown,"F":.systemMint,"I":.purple,"S":.systemYellow]
                let color = palette[element] ?? .gray
                fill.frame = ball.bounds
                fill.type = .radial
                fill.startPoint = CGPoint(x:0.28,y:0.22)
                fill.endPoint = CGPoint(x:1,y:1)
                fill.colors = [UIColor.white.cgColor,color.cgColor,color.cgColor]
                fill.cornerRadius = 18
                fill.masksToBounds = true
                ball.layer.addSublayer(fill)
                ball.layer.shadowOffset = CGSize(width:0,height:4)
                ball.layer.shadowOpacity = 0.22
                ball.layer.shadowRadius = 5
                let caption = UILabel(frame:ball.bounds)
                caption.font = .systemFont(ofSize:15,weight:.bold)
                caption.text = element
                caption.textAlignment = .center
                caption.textColor = ["H","S","F"].contains(element) ? .black : .white
                ball.addSubview(caption)
                window.addSubview(ball)
                token = ball
            }
            token?.center = CGPoint(x:p.x,y:p.y-24)
        }
        private func lower() {
            token?.removeFromSuperview()
            token = nil
        }
        override func willMove(toWindow newWindow:UIWindow?) {
            if newWindow == nil { lower() }
            super.willMove(toWindow:newWindow)
        }
        override func touchesBegan(_ touches:Set<UITouch>,with event:UIEvent?) {
            guard let touch = touches.first else {return}
            start = touch.location(in:window)
            dragging = false
            backgroundColor = UIColor.systemIndigo.withAlphaComponent(0.12)
            layer.cornerRadius = 12
        }
        override func touchesMoved(_ touches:Set<UITouch>,with event:UIEvent?) {
            guard let touch = touches.first,let lab,let stage = lab.scene.view else {return}
            let p = touch.location(in:window)
            if hypot(p.x-start.x,p.y-start.y)>7 { dragging = true }
            if dragging {
                let q = touch.location(in:stage)
                // Over the tray the atom is still in the hand, not on the bench.
                if stage.bounds.contains(q) && p.y < lab.trayTop {
                    lower()
                    lab.scene.previewAtom(element,at:q)
                } else {
                    if token == nil { lab.scene.cancelAtom() }
                    lift(p)
                }
            }
        }
        override func touchesEnded(_ touches:Set<UITouch>,with event:UIEvent?) {
            lower()
            backgroundColor = .clear
            guard let lab,let touch = touches.first,let stage = lab.scene.view else {return}
            let p = touch.location(in:window)
            if dragging || hypot(p.x-start.x,p.y-start.y)>7 {
                if p.y < lab.trayTop { lab.scene.releaseAtom(element,at:touch.location(in:stage)) }
                else { lab.scene.cancelAtom() }
            } else { lab.addElement(element) }
        }
        override func touchesCancelled(_ touches:Set<UITouch>,with event:UIEvent?) {
            lower()
            backgroundColor = .clear
            lab?.scene.cancelAtom()
        }
    }
}

struct StructureNotes:View {
    let lab:Lab
    var body:some View {
        let g = lab.bench
        let ids = g.focus
        let info = g.insight(ids,catalog:lab.catalog)
        if ids.isEmpty {
            Section("Choose a molecule") {
                Text("Tap an atom, then reopen this panel for functional groups and everyday examples.")
            }
        } else {
            DiscoveryPanel(lab:lab,info:info)
            if info.open > 0 || info.use == nil {
                Section("Structure notes") {
                    if info.open > 0 {
                        Text("This sketch has \(info.open) open valence units. Add atoms or use Fill H to complete it. The examples below describe only groups already present.")
                        if let completion = info.completion {
                            VStack(alignment:.leading,spacing:4) {
                                Text("WITH FILL H").font(.caption2.bold()).tracking(1.2).foregroundStyle(Color.indigoBlue)
                                Text(completion).font(.headline)
                                Button("Complete with hydrogen") { lab.panel = nil; lab.fillHydrogen() }
                                    .buttonStyle(.borderedProminent).disabled(!lab.active)
                            }.padding(.vertical,4)
                        }
                    } else {
                        Text("No verified use for this exact sketch is in the offline collection. Examples describe related structures.")
                    }
                }
            }
            if let combo = info.combination {
                Section("How the groups work together") { Text(combo) }
            }
            if !info.families.isEmpty {
                Section {
                    ForEach(info.families,id:\.self) { family in
                        VStack(alignment:.leading,spacing:7) {
                            HStack {
                                Text(family.rawValue).font(.headline)
                                if let n = info.counts[family], n > 1 { Text("× \(n)").bold() }
                                Spacer()
                                Text(family.motif).font(.system(.subheadline,design:.monospaced)).foregroundStyle(Color.indigoBlue)
                            }
                            Text(family.example).font(.subheadline)
                        }.padding(.vertical,5)
                    }
                } header: { Text("Functional groups & examples") }
                footer: { Text("A shared group can explain a property. It does not establish the uses or safety of an unfamiliar compound.") }
            } else if info.use == nil && info.combination == nil {
                Section("Functional groups") { Text("No supported group detected yet. Try attaching H to an oxygen that is singly bonded to a saturated carbon.") }
            }
        }
    }
}

import SwiftUI
import simd

// The target is a lightweight orthographic view of the actual goal graph.
// A second ARView would compete for the camera and GPU.
struct TargetModel: View {
    let graph: Bench
    @StateObject private var pose = TargetPose()
    @GestureState private var drag: CGSize = .zero
    private func rotation(_ d: CGSize) -> simd_quatf {
        simd_quatf(angle:Float(d.width)*0.022,axis:[0,1,0]) *
        simd_quatf(angle:Float(d.height)*0.022,axis:[1,0,0])
    }
    var body: some View {
        let q = rotation(drag)*pose.turn
        Canvas { context,size in
            let points = graph.sites.mapValues { q.act($0.p) }
            let extent = points.map { i,p in simd_length(p) + graph.sites[i]!.atom.radius }.max() ?? 1
            let scale = min(size.width,size.height)*0.47/CGFloat(extent)
            func center(_ i:Int) -> CGPoint {
                let p = points[i]!
                return CGPoint(x:size.width/2+CGFloat(p.x)*scale,y:size.height/2-CGFloat(p.y)*scale)
            }
            for bond in graph.edges {
                let a = center(bond.a), b = center(bond.b)
                let dx = b.x-a.x, dy = b.y-a.y, length = max(0.1,hypot(dx,dy))
                for k in 0..<bond.order {
                    let offset = (CGFloat(k)-CGFloat(bond.order-1)/2)*scale*0.24
                    var path = Path()
                    path.move(to:CGPoint(x:a.x-dy/length*offset,y:a.y+dx/length*offset))
                    path.addLine(to:CGPoint(x:b.x-dy/length*offset,y:b.y+dx/length*offset))
                    context.stroke(path,with:.color(Color(white:0.48)),lineWidth:max(1.6,scale*(bond.order == 1 ? 0.19 : 0.13)))
                }
            }
            for i in points.keys.sorted(by: { points[$0]!.z < points[$1]!.z }) {
                let site = graph.sites[i]!, p = center(i)
                let r = CGFloat(site.atom.radius)*scale*0.91
                let color = ["H":Color.white,"C":.ink,"O":.red,"N":.indigoBlue][site.element] ?? .gray
                let outline = Path(ellipseIn:CGRect(x:p.x-r,y:p.y-r,width:2*r,height:2*r))
                let stops = Gradient(colors:[.white,color,color,color.mixShadow])
                context.fill(outline,with:.radialGradient(stops,center:CGPoint(x:p.x-r*0.32,y:p.y-r*0.38),startRadius:0,endRadius:r*1.35))
                context.stroke(outline,with:.color(Color.ink.opacity(0.22)),lineWidth:0.8)
            }
        }.contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance:2)
                .updating($drag) { value,state,_ in state = value.translation }
                .onEnded { pose.turn = rotation($0.translation)*pose.turn })
            .accessibilityLabel("Target model. Drag to rotate.")
    }
}

private extension Color {
    var mixShadow: Color {
        if self == .white { return Color(white:0.68) }
        if self == .red { return Color(red:0.58,green:0.03,blue:0.08) }
        return .ink
    }
}

struct PuzzleHeader: View {
    @ObservedObject var lab: Lab
    private var round: Puzzle { lab.puzzle.round }
    private var level: Level { lab.puzzle.level }
    private var shown: Bool { lab.cardShown }
    private var hidesName: Bool { level == .riddle && !shown }
    @ViewBuilder private var model: some View {
        TargetModel(graph:round.target.model)
            .frame(height:lab.targetExpanded ? 210 : 96)
            .id(round.id)
            .background(Color.indigoBlue.opacity(0.07),in:RoundedRectangle(cornerRadius:13))
            .overlay(alignment:.topTrailing) {
                if lab.glance > 0 {
                    Text("\(lab.glance)").font(.caption.bold().monospacedDigit()).foregroundStyle(.white)
                        .frame(width:22,height:22).background(Color.ink,in:Circle()).padding(5)
                        .accessibilityLabel("\(lab.glance) seconds left")
                }
            }
            .accessibilityValue(round.target.sketch)
        Button { lab.targetExpanded.toggle() } label: {
            HStack {
                Text(round.target.formula).font(.subheadline.bold()).foregroundStyle(Color.ink)
                Spacer()
                Image(systemName:lab.targetExpanded ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right")
                    .font(.caption.bold())
            }.frame(minHeight:24)
        }.accessibilityLabel(lab.targetExpanded ? "Shrink target" : "Enlarge target")
    }
    var body: some View {
        HStack(alignment:.top) {
            VStack(alignment:.leading,spacing:3) {
                HStack {
                    Button { lab.pickingRound = true } label: {
                        Text("\(round.isRepair ? "REWIRE" : "CREATE")  ·  \(lab.puzzle.index+1)/\(Puzzle.rounds.count)")
                            .tracking(1).font(.caption2.bold()).lineLimit(1).minimumScaleFactor(0.8).frame(minHeight:24)
                    }.accessibilityLabel("Choose puzzle")
                    Spacer(minLength:4)
                    if !shown {
                        Button(action:lab.peek) { Image(systemName:"eye").font(.subheadline.bold()).frame(width:34,height:24).contentShape(Rectangle()) }
                            .accessibilityLabel("Peek").accessibilityHint("Shows the model for five seconds")
                    }
                }
                if hidesName {
                    Text(round.riddle).font(.subheadline.weight(.medium))
                        .fixedSize(horizontal:false,vertical:true)
                } else {
                    Text(round.target.name).font(.headline).lineLimit(1).minimumScaleFactor(0.67)
                }
                if shown { model }
                else if !hidesName { Text(round.target.formula).font(.subheadline.bold()) }
            }.padding(.horizontal,12).padding(.vertical,9)
                .frame(width:lab.targetExpanded ? nil : hidesName ? 236 : 166)
                .background(.regularMaterial,in:RoundedRectangle(cornerRadius:21))
            Spacer(minLength:0)
            VStack(spacing:7) {
                Button(action:lab.toggleAR) {
                    Label(lab.isAR ? "3D" : "AR", systemImage:lab.isAR ? "cube" : "arkit")
                        .font(.subheadline.bold()).foregroundStyle(.white)
                        .padding(.horizontal,13).frame(height:40)
                        .background(Color.indigoBlue,in:Capsule())
                }
                if lab.active {
                    RoundButton(icon:"arrow.uturn.backward",label:"Undo") { lab.history(false) }
                        .disabled(lab.timeline.past.isEmpty)
                    RoundButton(icon:"arrow.uturn.forward",label:"Redo") { lab.history(true) }
                        .disabled(lab.timeline.future.isEmpty)
                    RoundButton(icon:"lightbulb",label:"Hint") {
                        lab.say(round.hint(for:lab.bench),seconds:6)
                    }
                    if lab.isAR { RoundButton(icon:"viewfinder",label:"Place again") { lab.scene.relocate() } }
                }
            }.fixedSize()
        }
    }
}

struct PuzzlePicker: View {
    @ObservedObject var lab: Lab
    var body: some View {
        NavigationStack {
            List {
                Section {
                    Picker("Level",selection:Binding(get:{lab.puzzle.level},set:{lab.play($0,listing:true)})) {
                        ForEach(Level.allCases) { Text($0.rawValue).tag($0) }
                    }.pickerStyle(.segmented)
                    Text(lab.puzzle.level.rule).font(.subheadline)
                    Label("\(lab.puzzle.count) of \(Puzzle.rounds.count) solved",systemImage:"checkmark.seal.fill")
                        .font(.headline).foregroundStyle(Color.indigoBlue)
                    ProgressView(value:Double(lab.puzzle.count),total:Double(Puzzle.rounds.count))
                }
                ForEach([false,true],id:\.self) { repair in
                    Section(repair ? "Rewire · Keep every atom, then classify" : "Create · Build from the tray") {
                        ForEach(Puzzle.rounds.indices.filter { Puzzle.rounds[$0].isRepair == repair },id:\.self) { i in
                            let round = Puzzle.rounds[i], done = lab.puzzle.isSolved(i)
                            Button {
                                if i == lab.puzzle.index { lab.pickingRound = false }
                                else { lab.startRound(i) }
                            } label: {
                                HStack {
                                    Image(systemName:done ? "checkmark.circle.fill" : "\(i+1).circle")
                                        .foregroundStyle(done ? Color.green : Color.indigoBlue)
                                    VStack(alignment:.leading,spacing:3) {
                                        Text(lab.puzzle.level == .riddle && !done ? "Riddle \(i+1)" : round.target.name).font(.headline).foregroundStyle(Color.ink)
                                        Text(round.source.map { "Start with " + $0.name } ?? round.target.formula)
                                            .font(.caption).foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    if lab.puzzle.index == i { Text("Current").font(.caption.bold()) }
                                }
                            }
                        }
                    }
                }
            }.navigationTitle("Puzzles").navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement:.confirmationAction) { Button("Done") { lab.pickingRound = false } } }
        }.preferredColorScheme(.light).tint(.indigoBlue)
    }
}

struct PuzzleBar: View {
    @ObservedObject var lab: Lab
    private var round: Puzzle { lab.puzzle.round }
    private var graph: Bench { lab.bench }
    private var status: String {
        if lab.picked != nil { return "Change the order or cut this bond." }
        if lab.joinable != nil { return "Join the two selected atoms." }
        if graph.sites.isEmpty { return "Drag an atom onto the bench to begin." }
        if round.isRepair && lab.timeline.past.isEmpty { return "Start with \(round.source!.name). Tap a bond or hold and pull." }
        if let other = round.rival(graph) {
            return other.isEmpty ? "Every bond is full, but this isn’t the one. Try another arrangement."
                : "That’s \(other.prefix(1).lowercased() + other.dropFirst()). A real molecule, but not this one."
        }
        if graph.parts.count > 1 { return "Tap two open ends to join them." }
        if graph.sites.count == round.target.model.sites.count { return "Right atoms. Check the connections and bond orders." }
        if let i = graph.selected, let atom = graph.sites[i] {
            return "\(atom.element) selected  ·  \(graph.free(i)) open  ·  Drag to attach"
        }
        return lab.cardShown ? "Match the target. Drag its image to turn it." : "Tap an open end, then add the next atom."
    }
    var body: some View {
        let matched = round.matches(graph)
        VStack(spacing:7) {
            HStack(spacing:8) {
                Button { lab.pickingRound = true } label: {
                    Label(lab.puzzle.level.rawValue,systemImage:lab.puzzle.level.icon).font(.subheadline.bold())
                }.accessibilityLabel("Choose level")
                Spacer()
                Text("\(graph.sites.count)/\(round.target.model.sites.count) atoms  ·  \(graph.edges.count)/\(round.target.model.edges.count) links")
                    .font(.caption.monospacedDigit()).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.78)
                Spacer()
                Button { lab.startRound(lab.puzzle.index) } label: {
                    Image(systemName:"arrow.counterclockwise").frame(width:34,height:32)
                }.accessibilityLabel("Restart puzzle")
            }
            if matched {
                finish
            } else {
                Text(status).font(.footnote.weight(.medium)).multilineTextAlignment(.center)
                    .fixedSize(horizontal:false,vertical:true)
                if let b = lab.picked {
                    HStack {
                        Button { lab.cut(b) } label: { Label("Cut",systemImage:"scissors") }.buttonStyle(.bordered)
                        BondCard(lab:lab,bond:b)
                    }
                } else {
                    controls
                }
            }
        }.padding(.horizontal,12).padding(.vertical,8)
            .background(.regularMaterial,in:RoundedRectangle(cornerRadius:22))
            .background(GeometryReader { area in
                Color.clear.onAppear { lab.trayTop = area.frame(in:.global).minY }
                    .onChange(of:area.frame(in:.global).minY) { _,y in lab.trayTop = y }
            }).onDisappear { lab.trayTop = .infinity }
    }

    @ViewBuilder private var controls: some View {
        HStack(spacing:6) {
            if let (a,b) = lab.joinable {
                Button("Join \(graph.sites[a]!.element)\(["","–","=","≡"][lab.order])\(graph.sites[b]!.element)") {
                    lab.bind(a,b,order:lab.order)
                }.buttonStyle(MainButton())
            } else if !round.isRepair {
                ForEach(round.elements,id:\.self) { e in
                    let left = round.remaining(e,in:graph)
                    AtomTile(lab:lab,element:e,bare:true)
                        .allowsHitTesting(left > 0).opacity(left == 0 ? 0.28 : 1)
                        .overlay(alignment:.topTrailing) {
                            Text("\(left)").font(.caption2.bold().monospacedDigit())
                                .foregroundStyle(.white).frame(width:18,height:18).background(Color.ink,in:Circle())
                                .allowsHitTesting(false)
                        }.accessibilityValue("\(left) left")
                }
            } else {
                let label = graph.selected.flatMap { id in graph.sites[id].map { "\($0.element) · \(graph.free(id)) open" } }
                Text(label ?? "\(graph.parts.count) pieces").font(.subheadline.bold())
                Spacer()
            }
            BondTools(lab:lab)
        }
    }

    @ViewBuilder private var finish: some View {
        if round.isRepair && !lab.puzzle.classified {
            Text("Structure matched. Which group did you make?").font(.subheadline.bold()).multilineTextAlignment(.center)
            if let wrong = lab.puzzle.wrong {
                Text("\(wrong.rawValue) needs \(wrong.motif). That isn’t in your structure. Try again.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            HStack(spacing:4) {
                ForEach(round.choices,id:\.self) { option in
                    Button(option.rawValue) { lab.classify(option) }
                        .font(.caption.bold()).buttonStyle(.bordered).disabled(option == lab.puzzle.wrong)
                }
            }
        } else {
            Label(round.target.name + " matched",systemImage:"checkmark.seal.fill")
                .font(.headline).foregroundStyle(Color(red:0.04,green:0.48,blue:0.31))
            Text(round.answer.map { $0.rawValue + "  ·  " + $0.motif } ?? round.target.sketch)
                .font(.subheadline.weight(.medium))
            if lab.puzzle.level != .see {
                Text(lab.card.peeks == 0 ? "\(lab.puzzle.level.rawValue)  ·  No peeks" : "\(lab.puzzle.level.rawValue)  ·  \(lab.card.peeks) peek\(lab.card.peeks == 1 ? "" : "s")")
                    .font(.caption.bold()).foregroundStyle(.secondary)
            }
            HStack(spacing:8) {
                if let harder = lab.puzzle.level.harder {
                    Button { lab.play(harder) } label: {
                        Label(harder.rawValue,systemImage:harder.icon).font(.subheadline.bold()).frame(minHeight:34)
                    }.buttonStyle(.bordered).accessibilityHint("Play this round again with less help")
                }
                if let next = lab.puzzle.next {
                    Button(lab.puzzle.level == .riddle ? "Next riddle" : "Next · " + Puzzle.rounds[next].target.name) { lab.startRound(next) }
                        .buttonStyle(MainButton())
                } else {
                    Button("All solved · Pick a level") { lab.pickingRound = true }.buttonStyle(MainButton())
                }
            }
        }
    }
}

private final class TargetPose: ObservableObject {
    @Published var turn = simd_quatf(angle:0.3,axis:[0,1,0])
}

/// Cut a bond of the selected atom, or set the order of the next one.
struct BondTools: View {
    @ObservedObject var lab: Lab
    private var graph: Bench { lab.bench }
    /// Name each cut by the group on its far side. Identical choices, such as
    /// three hydrogens on one carbon, appear once.
    private func cuts(from i: Int) -> [(label: String, edge: Bond)] {
        var seen = Set<String>(), out = [(label: String, edge: Bond)]()
        for j in graph.neighbors(i).sorted() {
            guard let edge = graph.edge(i,j) else { continue }
            let label = "Cut " + group(i) + edge.symbol + group(j)
            if seen.insert(label).inserted { out.append((label,edge)) }
        }
        return out
    }
    private func group(_ i: Int) -> String {
        let element = graph.sites[i]?.element ?? ""
        let n = graph.neighbors(i).filter { graph.sites[$0]?.element == "H" }.count
        return element == "H" || n == 0 ? element : element + "H" + (n > 1 ? ["","","₂","₃","₄"][min(n,4)] : "")
    }
    var body: some View {
        HStack(spacing:6) {
                if let i = graph.selected, !graph.neighbors(i).isEmpty {
                    Menu {
                        ForEach(cuts(from:i),id:\.label) { item in
                            Button(item.label) { lab.cut(item.edge) }
                        }
                    } label: { Image(systemName:"scissors").frame(width:38,height:44) }
                        .accessibilityLabel("Cut a bond")
                }
                Menu {
                    ForEach(1...3,id:\.self) { n in
                        Button(["Single","Double","Triple"][n-1]) { lab.order = n }
                    }
                } label: {
                    Image(systemName:["minus","equal","line.3.horizontal"][lab.order-1])
                        .font(.body.bold()).frame(width:40,height:40)
                        .background(Color.indigoBlue.opacity(0.1),in:RoundedRectangle(cornerRadius:12))
                }.accessibilityLabel("Bond order").accessibilityValue(["Single","Double","Triple"][lab.order-1])
        }
    }
}

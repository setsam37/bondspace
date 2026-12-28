import SwiftUI

extension Color {
    init(hex: UInt32) {
        self.init(red:Double(hex >> 16 & 255)/255,green:Double(hex >> 8 & 255)/255,blue:Double(hex & 255)/255)
    }
}

struct ArtView: View {
    let art: Art
    var body: some View {
        Canvas { context,size in
            let k = min(size.width/CGFloat(Art.size.w),size.height/CGFloat(Art.size.h))
            let dx = (size.width-CGFloat(Art.size.w)*k)/2, dy = (size.height-CGFloat(Art.size.h)*k)/2
            func at(_ x: Double,_ y: Double) -> CGPoint { CGPoint(x:dx+CGFloat(x)*k,y:dy+CGFloat(y)*k) }
            for mark in art.marks {
                var path = Path()
                for step in Pen.steps(mark.d) {
                    switch step {
                    case let .move(x,y): path.move(to:at(x,y))
                    case let .line(x,y): path.addLine(to:at(x,y))
                    case let .curve(a,b,c,d,x,y): path.addCurve(to:at(x,y),control1:at(a,b),control2:at(c,d))
                    case .close: path.closeSubpath()
                    }
                }
                if let fill = mark.fill { context.fill(path,with:.color(Color(hex:fill).opacity(mark.alpha))) }
                if let line = mark.line {
                    context.stroke(path,with:.color(Color(hex:line).opacity(mark.alpha)),
                                   style:StrokeStyle(lineWidth:CGFloat(mark.width)*k,lineCap:.round,lineJoin:.round))
                }
            }
        }
    }
}

/// One full-screen comic panel. Tapping the picture turns the page.
struct ComicPage: View {
    @ObservedObject var lab: Lab
    let page: Page
    private var last: Bool { lab.tale.finished }
    var body: some View {
        VStack(alignment:.leading,spacing:12) {
            HStack {
                GameSwitch(lab:lab)
                Spacer()
                if lab.tale.beat > 0 {
                    Button { lab.turnPage(back:true) } label: { Image(systemName:"chevron.left").font(.body.bold()).frame(width:44,height:36) }
                        .accessibilityLabel("Previous page")
                }
            }
            Text(page.caption).font(.headline).foregroundStyle(Color.ink)
                .padding(.horizontal,14).padding(.vertical,9)
                .background(Color(hex:0xFFE48A),in:RoundedRectangle(cornerRadius:6))
                .overlay(RoundedRectangle(cornerRadius:6).strokeBorder(Color.ink,lineWidth:2))
            ArtView(art:page.art)
                .aspectRatio(CGFloat(Art.size.w/Art.size.h),contentMode:.fit)
                .clipShape(RoundedRectangle(cornerRadius:16))
                .overlay(RoundedRectangle(cornerRadius:16).strokeBorder(Color.ink,lineWidth:3))
                .frame(maxWidth:.infinity,maxHeight:.infinity)
                .contentShape(Rectangle())
                .onTapGesture { if !last { lab.turnPage() } }
                .accessibilityHidden(true)
            Text(page.line).font(.title3.weight(.semibold)).foregroundStyle(Color.ink)
                .fixedSize(horizontal:false,vertical:true)
                .frame(maxWidth:.infinity,alignment:page.other ? .trailing : .leading)
                .padding(.horizontal,16).padding(.vertical,13)
                .background(Color.white,in:RoundedRectangle(cornerRadius:20))
                .overlay(RoundedRectangle(cornerRadius:20).strokeBorder(Color.ink,lineWidth:2))
            if last {
                Text(Story.note).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
                Button("Read it again",action:lab.rereadStory).buttonStyle(MainButton())
            } else {
                Button("Next") { lab.turnPage() }.buttonStyle(MainButton())
            }
        }.padding(.horizontal,16).padding(.vertical,8)
            .frame(maxWidth:.infinity,maxHeight:.infinity)
            .background(Color(hex:0xF3F6FF).ignoresSafeArea(.container,edges:.top))
    }
}

struct StoryHeader: View {
    @ObservedObject var lab: Lab
    var body: some View {
        if let t = lab.tale.trouble {
            HStack(alignment:.top) {
                VStack(alignment:.leading,spacing:4) {
                    HStack {
                        Text("MAKE").tracking(1).font(.caption2.bold()).foregroundStyle(Color.indigoBlue)
                        Spacer(minLength:4)
                        Button { lab.showWanted.toggle() } label: {
                            Image(systemName:lab.showWanted ? "book.fill" : "book").font(.subheadline.bold()).frame(width:36,height:26).contentShape(Rectangle())
                        }.accessibilityLabel(lab.showWanted ? "Close notebook" : "Look it up")
                    }
                    Text(t.want.name).font(.headline).lineLimit(1).minimumScaleFactor(0.7)
                    if lab.showWanted {
                        TargetModel(graph:t.want.model).frame(height:88).id(t.want.name)
                            .background(Color.indigoBlue.opacity(0.07),in:RoundedRectangle(cornerRadius:13))
                        Text(t.want.sketch).font(.caption.bold()).lineLimit(1).minimumScaleFactor(0.7)
                    } else {
                        Text(t.ask).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
                    }
                }.padding(.horizontal,12).padding(.vertical,9).frame(width:174)
                    .background(.regularMaterial,in:RoundedRectangle(cornerRadius:21))
                Spacer(minLength:0)
                VStack(spacing:7) {
                    Button(action:lab.toggleAR) {
                        Label(lab.isAR ? "3D" : "AR",systemImage:lab.isAR ? "cube" : "arkit")
                            .font(.subheadline.bold()).foregroundStyle(.white)
                            .padding(.horizontal,13).frame(height:40)
                            .background(Color.indigoBlue,in:Capsule())
                    }
                    if lab.active {
                        RoundButton(icon:"arrow.uturn.backward",label:"Undo") { lab.history(false) }
                            .disabled(lab.timeline.past.isEmpty)
                        RoundButton(icon:"arrow.uturn.forward",label:"Redo") { lab.history(true) }
                            .disabled(lab.timeline.future.isEmpty)
                        RoundButton(icon:"lightbulb",label:"Hint",action:lab.nextHint)
                        RoundButton(icon:"arrow.left.arrow.right",label:"Play Counter") { lab.choose(.counter) }
                        if lab.isAR { RoundButton(icon:"viewfinder",label:"Place again") { lab.scene.relocate() } }
                    }
                }.fixedSize()
            }
        }
    }
}

struct StoryBar: View {
    @ObservedObject var lab: Lab
    private var graph: Bench { lab.bench }
    /// Heat taken from or given back to the room so far.
    @ViewBuilder private func weather(_ t: Trouble) -> some View {
        let n = t.room(graph) ?? 0
        Label(n == 0 ? "Room temperature" : n < 0 ? "Room is down ≈ \(-n) kJ/mol" : "Room is up ≈ \(n) kJ/mol",
              systemImage:n == 0 ? "thermometer.medium" : n < 0 ? "thermometer.snowflake" : "thermometer.sun.fill")
            .font(.caption.bold().monospacedDigit())
            .foregroundStyle(n == 0 ? Color.secondary : n < 0 ? Color.indigoBlue : Color.orange)
    }
    var body: some View {
        if let t = lab.tale.trouble {
            VStack(spacing:7) {
                HStack {
                    weather(t)
                    Spacer()
                    Button(action:lab.startScene) { Image(systemName:"arrow.counterclockwise").frame(width:34,height:32) }
                        .accessibilityLabel("Start this one again")
                }
                if lab.tale.won {
                    Label(t.names(graph).joined(separator:" + "),systemImage:"checkmark.seal.fill")
                        .font(.headline).foregroundStyle(Color(red:0.04,green:0.48,blue:0.31))
                    Button("Use it") { lab.turnPage() }.buttonStyle(MainButton())
                } else {
                    Text(lab.picked != nil ? "Change the order or cut this bond." : lab.joinable != nil ? "Join the two selected atoms." : t.status(graph))
                        .font(.footnote.weight(.medium)).multilineTextAlignment(.center).fixedSize(horizontal:false,vertical:true)
                    EditRow(lab:lab)
                }
            }.padding(.horizontal,12).padding(.vertical,8)
                .background(.regularMaterial,in:RoundedRectangle(cornerRadius:22))
                .background(GeometryReader { area in
                    Color.clear.onAppear { lab.trayTop = area.frame(in:.global).minY }
                        .onChange(of:area.frame(in:.global).minY) { _,y in lab.trayTop = y }
                }).onDisappear { lab.trayTop = .infinity }
        }
    }
}

/// Type a molecule and be shown how to build it.
struct NotebookPanel: View {
    @ObservedObject var lab: Lab
    var body: some View {
        let found = Notebook.find(lab.notes)
        Section {
            TextField("Acetone, vinegar, C3H8O…",text:$lab.notes,axis:.horizontal)
                .autocorrectionDisabled().submitLabel(.go)
                .onSubmit { if let c = found.first { lab.guide(c) } }
            Text("Type a name, a nickname or a formula. Pick one and it shows you how to build it, one atom at a time.")
                .font(.footnote).foregroundStyle(.secondary)
        }
        Section(found.isEmpty ? "Not in the notebook yet" : lab.notes.isEmpty ? "Everything in here" : "Found \(found.count)") {
            if found.isEmpty { Text("It knows \(Compound.library.count) small molecules so far. Try acetone, vinegar or C2H6O.").foregroundStyle(.secondary) }
            ForEach(found,id:\.name) { c in
                Button { lab.guide(c) } label: {
                    HStack {
                        VStack(alignment:.leading,spacing:2) {
                            Text(c.name).font(.headline).foregroundStyle(Color.ink)
                            Text(c.sketch).font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Text(c.formula).foregroundStyle(.secondary)
                    }
                }
            }
        }
    }
}

/// Cut, join and bond order for whatever is selected.
struct EditRow: View {
    @ObservedObject var lab: Lab
    private var graph: Bench { lab.bench }
    var body: some View {
        if let b = lab.picked {
            HStack {
                Button { lab.cut(b) } label: { Label("Cut",systemImage:"scissors") }.buttonStyle(.bordered)
                BondCard(lab:lab,bond:b)
            }
        } else {
            HStack(spacing:6) {
                if let (a,b) = lab.joinable {
                    Button("Join \(graph.sites[a]!.element)\(["","–","=","≡"][lab.order])\(graph.sites[b]!.element)") {
                        lab.bind(a,b,order:lab.order)
                    }.buttonStyle(MainButton())
                } else {
                    Text(graph.selected.flatMap { i in graph.sites[i].map { "\($0.element) · \(graph.free(i)) open" } } ?? "Hold an atom, then pull")
                        .font(.subheadline.bold())
                    Spacer()
                }
                BondTools(lab:lab)
            }
        }
    }
}

struct GameSwitch: View {
    @ObservedObject var lab: Lab
    var body: some View {
        Picker("Game",selection:Binding(get:{lab.mode},set:{lab.choose($0)})) {
            Text("Story").tag(Mode.story)
            Text("Counter").tag(Mode.counter)
        }.pickerStyle(.segmented)
    }
}

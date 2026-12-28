import SwiftUI

private extension Order {
    var tint: UInt32 {
        ["Acetone":0xB79CFF,"Carbon dioxide":0xBFE6FF,"Water":0x3EA6FF,"Ethene":0xBFE8A0,"Acetic acid":0xF7D36B][want.name] ?? 0x6FD0F2
    }
}

/// Everything that happens away from the bench: the queue, the shelf, the
/// bottle and the verdict.
struct ShopScreen: View {
    @ObservedObject var lab: Lab
    private var shop: ShopProgress { lab.shop }
    var body: some View {
        VStack(spacing:12) {
            HStack {
                if shop.stage == .front || shop.stage == .closed { GameSwitch(lab:lab) }
                else { Text(Shop.title.uppercased()).tracking(1.2).font(.caption.bold()).foregroundStyle(Color.indigoBlue) }
                Spacer()
                Label(money(shop.tips),systemImage:"dollarsign.circle.fill").font(.subheadline.bold().monospacedDigit())
                    .foregroundStyle(Color(red:0.04,green:0.48,blue:0.31)).accessibilityLabel("Tips \(money(shop.tips))")
            }
            switch shop.stage {
            case .front: front
            case .shelf: shelf
            case .fill: FillView(lab:lab,filler:lab.filler)
            case .served: served
            case .closed: closed
            case .bench: EmptyView()
            }
        }.padding(.horizontal,16).padding(.vertical,8)
            .frame(maxWidth:.infinity,maxHeight:.infinity)
            .background(Color(hex:0xF3F6FF).ignoresSafeArea(.container,edges:.top))
    }
    private func money(_ x: Double) -> String { "$" + String(format:"%.2f",x) }

    @ViewBuilder private var front: some View {
        Bubble(name:"\(shop.order.customer)  ·  \(shop.index+1) of \(Shop.orders.count)",text:shop.order.need)
        Picture(art:Art.counter(shop.index,.asking))
        Button("Take the order",action:lab.takeOrder).buttonStyle(MainButton())
    }

    @ViewBuilder private var shelf: some View {
        Bubble(name:shop.order.customer,text:shop.order.need)
        Text("What will you make it from?").font(.headline).frame(maxWidth:.infinity,alignment:.leading)
        ForEach(Array(shop.order.shelf.indices),id:\.self) { i in
            let stock = shop.order.shelf[i]
            Button { lab.takeStock(i) } label: {
                HStack(spacing:14) {
                    TargetModel(graph:stock.start).frame(width:110,height:84).allowsHitTesting(false)
                        .background(Color.indigoBlue.opacity(0.07),in:RoundedRectangle(cornerRadius:13))
                    VStack(alignment:.leading,spacing:3) {
                        Text(stock.label).font(.headline).foregroundStyle(Color.ink).multilineTextAlignment(.leading)
                        Text(stock.formula).font(.subheadline).foregroundStyle(.secondary)
                    }
                    Spacer(minLength:0)
                    Image(systemName:"chevron.right").foregroundStyle(.secondary)
                }.padding(10).background(Color.white,in:RoundedRectangle(cornerRadius:18))
            }
        }
        Text("Count the atoms. One of these can’t work.").font(.footnote).foregroundStyle(.secondary)
        Spacer(minLength:0)
    }

    @ViewBuilder private var served: some View {
        if let s = shop.score {
            Bubble(name:shop.order.customer,text:shop.order.reaction(to:shop.bottled))
            Picture(art:Art.counter(shop.index,s.right ? .pleased : .annoyed))
            HStack(spacing:8) {
                Badge(title:"Order",value:s.order,color:0x37B58A)
                Badge(title:"Atoms",value:s.atoms,color:0xE8A317)
                Badge(title:"Fill",value:s.fill,color:0xE4572E)
                Badge(title:"Wait",value:s.wait,color:0x1F52EB)
            }
            Text(lesson(s)).font(.footnote.weight(.medium)).multilineTextAlignment(.center).fixedSize(horizontal:false,vertical:true)
            Button(shop.index+1 < Shop.orders.count ? "Next customer" : "Close up",action:lab.nextCustomer).buttonStyle(MainButton())
        }
    }
    private func lesson(_ s: ShopScore) -> String {
        guard s.right else { return "\(shop.order.customer) needed \(shop.order.want.name.lowercased()), \(shop.order.want.sketch). No tip." }
        let tip = "Tip \(money(s.tip)). "
        return tip+(s.atoms < 100 ? "Another ingredient would have wasted fewer atoms." : s.fill < 90 ? "Right molecule. Watch the line." : "Nothing on the shelf wastes fewer atoms.")
    }

    @ViewBuilder private var closed: some View {
        let best = max(shop.tips,UserDefaults.standard.double(forKey:"counter.best"))
        Bubble(name:"Closing time",text:"\(shop.served) of \(Shop.orders.count) customers left happy. You made \(money(shop.tips)) in tips.")
        Picture(art:Art.crowd)
        Text("Best shift \(money(best))").font(.headline)
        Text(Story.note).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
        Button("Open again",action:lab.openShop).buttonStyle(MainButton())
    }
}

private struct Picture: View {
    let art: Art
    var body: some View {
        ArtView(art:art)
            .aspectRatio(CGFloat(Art.size.w/Art.size.h),contentMode:.fit)
            .clipShape(RoundedRectangle(cornerRadius:16))
            .overlay(RoundedRectangle(cornerRadius:16).strokeBorder(Color.ink,lineWidth:3))
            .frame(maxWidth:.infinity,maxHeight:.infinity)
            .accessibilityHidden(true)
    }
}

private struct Bubble: View {
    let name, text: String
    var body: some View {
        VStack(alignment:.leading,spacing:3) {
            Text(name).font(.caption.bold()).foregroundStyle(Color.indigoBlue)
            Text(text).font(.title3.weight(.semibold)).foregroundStyle(Color.ink).fixedSize(horizontal:false,vertical:true)
        }.frame(maxWidth:.infinity,alignment:.leading)
            .padding(.horizontal,16).padding(.vertical,11)
            .background(Color.white,in:RoundedRectangle(cornerRadius:20))
            .overlay(RoundedRectangle(cornerRadius:20).strokeBorder(Color.ink,lineWidth:2))
    }
}

private struct Badge: View {
    let title: String
    let value: Int
    let color: UInt32
    var body: some View {
        VStack(spacing:1) {
            Text("\(value)%").font(.headline.monospacedDigit())
            Text(title).font(.caption2.bold())
        }.foregroundStyle(.white).frame(maxWidth:.infinity,minHeight:50)
            .background(Color(hex:color),in:RoundedRectangle(cornerRadius:13))
    }
}

/// Hold to double. Let go at the line.
private struct FillView: View {
    @ObservedObject var lab: Lab
    @ObservedObject var filler: Filler
    @GestureState private var pressing = false
    private var fill: Filling { filler.fill }
    private var remark: String {
        if fill.spilled { return "Too much! It’s going everywhere." }
        if fill.level >= 0.95 && fill.level <= 1.05 { return "Right on the line." }
        if fill.level > 0.02 { return "Here it comes. Let go at the line." }
        if fill.doublings < 1 { return "You’ve made one molecule. Now double it, and keep doubling." }
        return fill.doublings < 40 ? "Still looks empty." : "Really. Keep going."
    }
    var body: some View {
        VStack(spacing:4) {
            Text(fill.text).font(.title2.bold().monospacedDigit()).foregroundStyle(Color.ink).lineLimit(1).minimumScaleFactor(0.6)
            Text("molecules of \(lab.shop.bottled.lowercased())  ·  \(Int(fill.doublings)) doublings").font(.footnote).foregroundStyle(.secondary)
        }
        Picture(art:Art.filling(fill.level,lab.shop.order.tint))
        Text(remark).font(.subheadline.weight(.semibold)).multilineTextAlignment(.center)
        HStack(spacing:10) {
            Text(fill.spilled ? "Full" : "Hold to double").font(.headline).foregroundStyle(.white)
                .frame(maxWidth:.infinity,minHeight:58)
                .background(fill.spilled ? Color.secondary : Color.indigoBlue.opacity(pressing ? 0.7 : 1),in:RoundedRectangle(cornerRadius:18))
                .contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance:0).updating($pressing) { _,state,_ in state = true })
                .onChange(of:pressing) { _,down in if down { lab.hold() } else { lab.letGo() } }
                .accessibilityAddTraits(.isButton)
                .accessibilityAction { while filler.fill.level < 0.99 { filler.fill.pour(0.01) } }
            if fill.level > 0.2 {
                Button("Hand it over",action:lab.serve).buttonStyle(MainButton())
            }
        }
        Text("Filling \(lab.shop.order.amount)").font(.caption).foregroundStyle(.secondary)
    }
}

/// The ticket, pinned over the bench.
struct ShopHeader: View {
    @ObservedObject var lab: Lab
    var body: some View {
        let order = lab.shop.order
        HStack(alignment:.top) {
            VStack(alignment:.leading,spacing:4) {
                HStack {
                    Text(order.customer.uppercased()).tracking(0.8).font(.caption2.bold()).foregroundStyle(Color.indigoBlue).lineLimit(1).minimumScaleFactor(0.7)
                    Spacer(minLength:4)
                    Button { lab.showWanted.toggle() } label: {
                        Image(systemName:lab.showWanted ? "book.fill" : "book").font(.subheadline.bold()).frame(width:36,height:24).contentShape(Rectangle())
                    }.accessibilityLabel(lab.showWanted ? "Back to the order" : "Clue")
                }
                Text(lab.showWanted ? order.clue : order.need).font(.caption.weight(.medium)).fixedSize(horizontal:false,vertical:true)
            }.padding(.horizontal,12).padding(.vertical,9).frame(width:186)
                .background(.regularMaterial,in:RoundedRectangle(cornerRadius:18))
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
                    RoundButton(icon:"lightbulb",label:"Tell me what to make",action:lab.revealOrder)
                    RoundButton(icon:"arrow.left.arrow.right",label:"Play Story") { lab.choose(.story) }
                    if lab.isAR { RoundButton(icon:"viewfinder",label:"Place again") { lab.scene.relocate() } }
                }
            }.fixedSize()
        }
    }
}

struct ShopBar: View {
    @ObservedObject var lab: Lab
    private var graph: Bench { lab.bench }
    var body: some View {
        let open = Shop.open(graph)
        VStack(spacing:7) {
            HStack {
                Button(action:lab.backToShelf) { Label("Shelf",systemImage:"chevron.left").font(.subheadline.bold()) }
                Spacer()
                Text(lab.shop.stock?.label ?? "").font(.caption).foregroundStyle(.secondary).lineLimit(1)
                Spacer()
                Button(action:lab.resetStock) { Image(systemName:"arrow.counterclockwise").frame(width:34,height:32) }
                    .accessibilityLabel("Start this ingredient again")
            }
            Text(lab.picked != nil ? "Change the order or cut this bond."
                 : lab.joinable != nil ? "Join the two selected atoms."
                 : open > 0 ? "\(open) open end\(open == 1 ? "" : "s"). Everything has to end up finished."
                 : lab.timeline.past.isEmpty ? "Take it apart and build what \(lab.shop.order.customer) needs." : "All finished. What goes in the bottle?")
                .font(.footnote.weight(.medium)).multilineTextAlignment(.center).fixedSize(horizontal:false,vertical:true)
            EditRow(lab:lab)
            if open == 0 && lab.picked == nil && !lab.timeline.past.isEmpty {
                HStack(spacing:8) {
                    ForEach(Shop.made(graph).prefix(3).map(\.name),id:\.self) { name in
                        Button { lab.bottle(name) } label: {
                            Label(name,systemImage:"waterbottle.fill").font(.subheadline.bold()).lineLimit(1).minimumScaleFactor(0.6)
                                .foregroundStyle(.white).frame(maxWidth:.infinity,minHeight:44)
                                .background(Color(red:0.04,green:0.48,blue:0.31),in:RoundedRectangle(cornerRadius:14))
                        }.accessibilityLabel("Bottle \(name)")
                    }
                }
            }
        }.padding(.horizontal,12).padding(.vertical,8)
            .background(.regularMaterial,in:RoundedRectangle(cornerRadius:22))
            .background(GeometryReader { area in
                Color.clear.onAppear { lab.trayTop = area.frame(in:.global).minY }
                    .onChange(of:area.frame(in:.global).minY) { _,y in lab.trayTop = y }
            }).onDisappear { lab.trayTop = .infinity }
    }
}

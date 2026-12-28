import SwiftUI

struct DiscoveryPanel: View {
    @ObservedObject var lab: Lab
    let info: Insight
    var body: some View {
        let g = lab.bench
        let ids = g.focus
        let name = g.label(ids,lab.catalog)
        let record = Compound.named(name)
        Section("Discover  ·  " + g.formula(ids)) {
            VStack(alignment:.leading,spacing:5) {
                Text(name).font(.title2.bold())
                if let record {
                    Text(record.sketch).font(.system(.headline,design:.rounded)).foregroundStyle(Color.indigoBlue)
                    if record.systematic != name { Text("Systematic name · " + record.systematic).font(.subheadline) }
                }
                let mass = ids.compactMap { g.sites[$0]?.mass }.reduce(0,+)
                Text(String(format:"%.2f g/mol",mass) + "   ·   \(ids.count) atoms")
                    .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
            }
            if let use = info.use { Text(use) }
            if let record, !record.alternatives.isEmpty {
                NavigationLink {
                    List {
                        Section("Your structure") {
                            Text(record.name + "  ·  " + record.sketch).bold()
                            Text("Every option keeps the same atoms and changes which ones are bonded. Undo brings back the original.")
                        }
                        Section("Other arrangements · " + record.formula) {
                            ForEach(record.alternatives,id:\.name) { alternative in
                                let notes = alternative.model.insight(alternative.model.focus,catalog:lab.catalog)
                                VStack(alignment:.leading,spacing:8) {
                                    Text(alternative.name).font(.headline)
                                    Text(alternative.sketch).font(.system(.body,design:.rounded)).foregroundStyle(Color.indigoBlue)
                                    Text(notes.use ?? notes.families.first?.example ?? "Compare how the carbon chain branches.").font(.subheadline)
                                    Button("Rearrange these atoms") { lab.compare(alternative) }
                                        .buttonStyle(.borderedProminent).disabled(!lab.active)
                                }.padding(.vertical,4)
                            }
                        }
                        Text("This compares structures. It does not simulate a reaction between isomers.").font(.footnote)
                    }.navigationTitle("Same formula").navigationBarTitleDisplayMode(.inline)
                } label: { Label("Compare isomers",systemImage:"arrow.triangle.swap") }
            }
            if !info.families.isEmpty {
                ScrollView(.horizontal,showsIndicators:false) {
                    HStack {
                        ForEach(info.families,id:\.self) { family in
                            Button {
                                lab.showGroup(lab.highlight == family ? nil : family)
                            } label: {
                                Label((lab.highlight == family ? "Hide " : "Show ") + family.rawValue.lowercased(),
                                      systemImage:"scope")
                            }.buttonStyle(.bordered).font(.subheadline.bold())
                        }
                    }
                }.disabled(!lab.active)
            }
            let reactions = Experiment.all.filter { $0.inputs.contains(where:{ $0.molecule.name == name }) }
            ForEach(reactions) { recipe in
                Button { lab.selectReaction(recipe) } label: {
                    Label("Try “\(recipe.id)” in React",systemImage:"flask")
                }
            }
        }
        if let i = g.selected, let site = g.sites[i] {
            Section("Selected atom  ·  " + site.element) {
                if let shape = g.shape(at:i) {
                    LabeledContent("Idealized shape",value:shape)
                    DisclosureGroup("Angles in this sketch") {
                        ForEach(Array(g.angles(at:i).enumerated()),id:\.offset) { _,angle in
                            Text(angle).monospacedDigit()
                        }
                    }
                }
                Toggle("Show bond polarity",isOn:$lab.layers.polarity)
                if lab.layers.polarity {
                    Text("Pink dots mark the end of each polar bond that attracts electrons more strongly. More dots mean a larger difference. Pink atoms attract more overall, teal less. This is a qualitative model.").font(.footnote)
                    ForEach(g.neighbors(i),id:\.self) { j in
                        if let neighbor = g.sites[j] {
                            let d = site.chi - neighbor.chi
                            let pull = d == 0 ? "Equal pull" : "Toward " + (d > 0 ? site.element : neighbor.element)
                            LabeledContent(site.element + "–" + neighbor.element,value:pull + String(format:" · Δχ %.2f",abs(d)))
                                .font(.subheadline)
                        }
                    }
                }
            }
        }
    }
}

struct ReactionControls: View {
    @ObservedObject var lab: Lab
    var body: some View {
        let trial = lab.trial
        let recipe = trial.recipe
        VStack(spacing:8) {
            HStack {
                Menu {
                    ForEach(Experiment.all) { recipe in
                        Button(recipe.id) { lab.selectReaction(recipe) }
                    }
                    Button("Vinegar + baking soda") { lab.selectReaction(nil) }
                } label: {
                    Label(lab.carbonQuiz ? "Vinegar + baking soda" : recipe.id,systemImage:"chevron.down.circle.fill")
                        .font(.subheadline.bold())
                }
                Spacer()
                if !lab.carbonQuiz && lab.phase == .question {
                    Button("Balance") { lab.panel = .balance }.font(.subheadline.bold())
                }
            }.disabled(lab.phase == .tracing)
            if !lab.carbonQuiz {
                Text(recipe.equation(lab.phase == .products ? recipe.ratio : trial.coefficients))
                    .font(.system(.title3,design:.rounded,weight:.bold)).lineLimit(1).minimumScaleFactor(0.7)
                    .foregroundStyle(recipe.balanced(trial.coefficients) ? Color.ink : Color.orange)
                switch lab.phase {
                case .question:
                    HStack(spacing:8) {
                        ForEach(recipe.inputs.indices,id:\.self) { i in
                            HStack(spacing:5) {
                                Button { change(i,-1) } label: { Image(systemName:"minus").frame(width:32,height:38) }
                                    .disabled(trial.stock[i] == 0).accessibilityLabel("Remove " + recipe.inputs[i].symbol)
                                Text("\(trial.stock[i]) " + recipe.inputs[i].symbol)
                                    .font(.subheadline.bold().monospacedDigit()).lineLimit(1).minimumScaleFactor(0.7)
                                    .frame(maxWidth:.infinity)
                                Button { change(i,1) } label: { Image(systemName:"plus").frame(width:32,height:38) }
                                    .disabled(trial.stock[i] == 6).accessibilityLabel("Add " + recipe.inputs[i].symbol)
                            }.background(Color.indigoBlue.opacity(0.07),in:RoundedRectangle(cornerRadius:12))
                        }
                    }
                    Text(trial.batches == 0 ? "Add molecules to complete one set" : trial.limiter + "  ·  Max " + trial.products)
                        .font(.caption.weight(.medium)).foregroundStyle(.secondary)
                    HStack {
                        Button { lab.panel = .conditions } label: {
                            Label("Energy \(Int(trial.energy))",systemImage:"slider.horizontal.3")
                                .font(.subheadline.bold()).frame(height:36)
                        }.buttonStyle(.bordered).accessibilityLabel("Energy, orientation and catalyst")
                        Button(!recipe.balanced(trial.coefficients) ? "Balance first" : "Run reaction",action:lab.startTrial)
                            .buttonStyle(MainButton()).disabled(trial.batches == 0).opacity(trial.batches == 0 ? 0.5 : 1)
                    }
                case .tracing:
                    VStack(spacing:8) {
                        ProgressView()
                        Text("Tracking the atoms…").font(.subheadline.bold())
                    }.frame(height:115)
                case .products:
                    VStack(spacing:4) {
                        Text(trial.products + " formed  ·  " + trial.remaining).font(.subheadline.bold())
                        Text("\(recipe.energy < 0 ? "Released" : "Absorbed") ≈ \(abs(recipe.energy)*trial.batches) kJ for equivalent molar amounts")
                            .font(.caption).foregroundStyle(.secondary)
                    }.multilineTextAlignment(.center)
                    HStack {
                        Button("Reset",action:lab.resetTrial).buttonStyle(.bordered)
                        Button("Inspect in Sandbox",action:lab.sendToSandbox).buttonStyle(MainButton())
                    }
                }
            }
        }
    }
    private func change(_ i:Int, _ amount:Int) {
        lab.trial.stock[i] = min(6,max(0,lab.trial.stock[i]+amount))
        lab.resetTrial()
    }
}

struct BalancePanel: View {
    @ObservedObject var lab: Lab
    var body: some View {
        let t = lab.trial
        let r = t.recipe
        let balanced = r.balanced(t.coefficients)
        Section {
            Text(r.equation(t.coefficients)).font(.system(.title3,design:.rounded,weight:.bold))
            ForEach(r.totals(t.coefficients),id:\.element) { row in
                HStack {
                    Text(row.element).bold()
                    Spacer()
                    Text("\(row.left)  →  \(row.right)").monospacedDigit()
                    Image(systemName:row.left == row.right ? "checkmark.circle.fill" : "exclamationmark.circle")
                        .foregroundStyle(row.left == row.right ? Color.green : Color.orange)
                }
            }
        } header: { Text(balanced ? "Balanced" : "Count each element") }
        footer: { Text("Coefficients set the ratio. The controls on the table set how many molecules you have.") }
        Section("Coefficients") {
            ForEach(r.species.indices,id:\.self) { i in
                Stepper((i < r.inputs.count ? "In   " : "Out   ") + "\(t.coefficients[i]) " + r.species[i].symbol,
                        value:$lab.trial.coefficients[i],in:1...6)
            }
            Button("Try from all ones") { lab.trial.coefficients = r.ratio.map { _ in 1 } }
            Button("Show smallest ratio") { lab.trial.coefficients = r.ratio }
            if balanced {
                Button("Use smallest balanced ratio") {
                    lab.trial.coefficients = r.ratio
                    lab.panel = nil
                }.buttonStyle(MainButton())
            }
        }
    }
}

struct ConditionsPanel: View {
    @ObservedObject var lab: Lab
    var body: some View {
        let t = lab.trial
        Section("Activation energy · relative scale") {
            BarrierPlot(trial:t).frame(height:104)
            LabeledContent("Input \(Int(t.energy))",value:"Barrier \(Int(t.barrier))")
                .font(.subheadline.bold().monospacedDigit())
            Slider(value:$lab.trial.energy,in:0...100,step:1).accessibilityLabel("Input energy")
            Toggle("Catalyst",isOn:$lab.trial.catalyst)
            Text("A catalyst lowers the barrier. The starting and final energy levels stay the same.").font(.footnote)
        }
        if t.recipe.inputs.count > 1 {
            Section("Collision orientation") {
                LabeledContent("Approach angle",value:"\(Int(t.offset))°")
                Slider(value:$lab.trial.offset,in:-90...90,step:5).accessibilityLabel("Approach angle")
                Text("Try a glancing collision, then align the molecules near 0°.").font(.footnote)
            }
        }
        Section {
            Label(t.blocked ?? "Ready to react",systemImage:t.blocked == nil ? "checkmark.circle.fill" : "info.circle")
            Text("The horizontal line shows input energy. The curve shows the barrier. Energy and angle use illustrative scales and do not predict reaction rates.").font(.footnote)
        }
    }
}

struct BarrierPlot: View {
    let trial: Trial
    var body: some View {
        Canvas { ctx,size in
            let endothermic = trial.recipe.energy > 0
            func point(_ x:CGFloat,_ value:Double) -> CGPoint {
                CGPoint(x:6+(size.width-12)*x,y:6+(size.height-12)*CGFloat(1-value/145))
            }
            let level = endothermic ? 5.0 : 40.0
            func profile(_ height: Double) -> Path {
                var path = Path()
                path.move(to:point(0,level))
                path.addCurve(to:point(0.5,level+height),control1:point(0.25,level),control2:point(0.28,level+height))
                path.addCurve(to:point(1,endothermic ? 40 : 5),control1:point(0.72,level+height),control2:point(0.75,endothermic ? 40 : 5))
                return path
            }
            if trial.catalyst {
                ctx.stroke(profile(trial.barrier+23),with:.color(.secondary),style:StrokeStyle(lineWidth:2,dash:[4,4]))
            }
            ctx.stroke(profile(trial.barrier),with:.color(.indigoBlue),lineWidth:4)
            var input = Path()
            input.move(to:point(0,level+trial.energy))
            input.addLine(to:point(1,level+trial.energy))
            ctx.stroke(input,with:.color(trial.energy >= trial.barrier ? .green : .orange),lineWidth:2)
        }.accessibilityHidden(true)
    }
}

struct ReactionNotes: View {
    let trial: Trial
    var body: some View {
        let r = trial.recipe
        Section("Net reaction") {
            Text(r.equation(r.ratio)).font(.headline)
            Text(r.lesson)
            Text("Tap an atom to follow its gold ring through the reaction. Add or remove molecules to change the limiting reactant.")
            Text("Each model counts as one molecule. Only complete sets react. For energy comparisons, each model stands for one mole.")
        }
        Section("Gas-phase energy estimate") {
            let cost = r.inputs.reduce(0){ $0 + $1.bondSum * $1.number }
            LabeledContent("Break all starting bonds",value:"+\(cost)")
            LabeledContent("Form all product bonds",value:"−\(cost-r.energy)")
            Text("ΔH ≈ \(r.energy) kJ/mol of reaction · " + (r.energy < 0 ? "Exothermic" : "Endothermic")).bold()
            Text("Values use average bond energies for gases, including water vapor. This calculation is a bookkeeping path. The animation illustrates atom conservation, not the actual steps or rates.").font(.footnote)
        }
        Section("Atom balance per set") {
            ForEach(r.totals(r.ratio),id:\.element) { row in
                LabeledContent(row.element,value:"\(row.left) → \(row.right)")
            }
        }
    }
}

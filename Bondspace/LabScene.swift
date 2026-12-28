import SwiftUI
import RealityKit
import ARKit
import Combine

typealias V3 = SIMD3<Float>

struct Stage: UIViewRepresentable {
    let lab: Lab
    let ar: Bool
    func makeUIView(context: Context) -> ARView { lab.scene.mount(ar: ar) }
    func updateUIView(_ uiView: ARView, context: Context) {}
    static func dismantleUIView(_ view: ARView, coordinator: Void) {
        if view.cameraMode == .ar { view.session.pause() }
    }
}

@MainActor
final class LabScene: NSObject {
    weak var lab: Lab?
    weak var view: ARView?
    private var magnetView: MagnetHUD?
    private var held:ModelEntity?
    private var gestureFlight:Approach?
    private var arrival:BondArrival?
    private var arrivedAt:Double = 0
    private var impactBond:Bond?
    private var spent:ModelEntity?
    private var spentStart = V3.zero
    private var spentVelocity = V3.zero
    private var spentAt:Double = 0
    private var recycledAtoms:[Int:ModelEntity] = [:]
    private var recycledShadows:[Int:ModelEntity] = [:]
    private var recycledRods:[[Int]:[ModelEntity]] = [:]
    private var live:LiveBody?
    private var pace = Pace()
    private weak var contactMarks:Entity?
    private var party:(time:Double,full:Bool,round:Int)?
    private var fresh = [Bond]()
    private var impactEnergy:Int?
    private var holdAtom:Int?
    private var turnStart:Bench?
    private var lastTurn = simd_quatf(angle:0,axis:[0,1,0])
    private var lastValid = V3.zero
    private var blocked = false
    private var zoomGoal:Float?
    private var camera:PerspectiveCamera?
    private var framed = CGSize.zero
    private weak var panner:UIPanGestureRecognizer?
    private weak var holder:UILongPressGestureRecognizer?
    private var hintTime:Double = 0
    private var lock:Int?
    private var staged:Bench?
    private var heldName:String?
    private var looseID:Int?
    private var heldPoint:CGPoint?
    private var heldOrder = 0
    private var lockedOut:Int?
    private var freePosition:V3?
    private var gestureStart: Bench?
    private var grabbed:Int?
    private var pulling:Bond?
    private var motion:PullDynamics?
    private var motionTime:Double = 0
    private var pullAxis:CGPoint = .zero
    private var stressView:StressView?
    private var balls = [Int:ModelEntity]()
    private var shadesByID = [Int:ModelEntity]()
    private var movingLinks = [(Bond,[ModelEntity])]()
    private var weakDots = [ModelEntity]()
    private var resonanceMarks = [ModelEntity]()
    private var orbit = [(Int,Entity,V3)]()
    private let cold = SimpleMaterial(color:UIColor(white:0.72,alpha:1),roughness:0.38,isMetallic:true)
    private let warm = [UIColor.systemTeal,UIColor.systemYellow,UIColor.systemOrange,UIColor.systemRed].map{UnlitMaterial(color:$0)}
    private var startPoint = CGPoint.zero
    private var frameTime:Double = 0
    private let unit:Float = 0.028
    private var displayed = [Int:V3]()
    private var nodes = [Int:Entity]()
    private var anchor: AnchorEntity?
    private let rig = Entity()
    private var trace: Task<Void, Never>?
    private var collision: Collision?
    private var collisionStart: Double = 0
    private var reactionTable: ReactionTable?
    private var update: Cancellable?
    private var lastCheck: CFTimeInterval = 0
    private var zoom: Float = 1
    private var yaw: Float = -0.30, pitch: Float = 0.18
    private var positions: [Int: V3] = [:]
    private var meshes: [Float: MeshResource] = [:]
    private struct Cluster {
        let node: Entity
        let atoms: [ContactSphere]
        let shadows: [ModelEntity]
        let guide: ModelEntity?
        let next: ContactSphere?
    }
    private var clusters = [Cluster]()
    private let shadowRoot = Entity()
    private var planeID: UUID?
    private var floorPivot: Entity?
    private var effects: BondFlare?
    private weak var activeCluster: Entity?
    private var flashOrigin = V3.zero
    private var flashStarted: CFTimeInterval = 0
    private var colors: [String: UIColor] {
        ["C": UIColor(red: 0.13, green: 0.19, blue: 0.31, alpha: 1),
         "H": UIColor(white: 0.98, alpha: 1),
         "O": UIColor(red: 0.98, green: 0.105, blue: 0.10, alpha: 1),
         "N": UIColor(red: 0.095, green: 0.35, blue: 1, alpha: 1)]
    }
    private let gold = UIColor(red: 1, green: 0.69, blue: 0.04, alpha: 1)

    func mount(ar: Bool) -> ARView {
        clear()
        let v = ARView(frame: .zero, cameraMode: ar ? .ar : .nonAR, automaticallyConfigureSession: false)
        view = v
        // None of these effects are used. Two pixels per point look the same on
        // smooth spheres and cost less than half of three.
        v.renderOptions = [.disableMotionBlur,.disableDepthOfField,.disableCameraGrain]
        v.contentScaleFactor = min(2,UIScreen.main.scale)
        v.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(tap)))
        // A single tap acts at once. A second tap then centers the molecule.
        let double = UITapGestureRecognizer(target:self,action:#selector(doubleTap))
        double.numberOfTapsRequired = 2
        v.addGestureRecognizer(double)
        let press = UILongPressGestureRecognizer(target:self,action:#selector(hold))
        press.minimumPressDuration = 0.24
        press.allowableMovement = 9
        v.addGestureRecognizer(press)
        holder = press
        let pan = UIPanGestureRecognizer(target:self, action:#selector(drag))
        pan.maximumNumberOfTouches = 1
        v.addGestureRecognizer(pan)
        panner = pan
        let pinching = UIPinchGestureRecognizer(target:self,action:#selector(pinch))
        pinching.delegate = self
        v.addGestureRecognizer(pinching)
        let twisting = UIRotationGestureRecognizer(target:self,action:#selector(twist))
        twisting.delegate = self
        v.addGestureRecognizer(twisting)
        let flare = BondFlare(frame:v.bounds)
        flare.autoresizingMask = [.flexibleWidth,.flexibleHeight]
        flare.isUserInteractionEnabled = false
        flare.backgroundColor = .clear
        flare.isOpaque = false
        flare.isHidden = true
        v.addSubview(flare)
        effects = flare
        let hud = MagnetHUD(frame:v.bounds)
        hud.backgroundColor = .clear
        hud.isUserInteractionEnabled = false
        hud.autoresizingMask = [.flexibleHeight,.flexibleWidth]
        hud.isHidden = true
        v.addSubview(hud)
        magnetView = hud
        let stress = StressView(frame:v.bounds)
        stress.isUserInteractionEnabled = false
        stress.isOpaque = false
        stress.backgroundColor = .clear
        stress.autoresizingMask = [.flexibleWidth,.flexibleHeight]
        stress.isHidden = true
        v.addSubview(stress)
        stressView = stress
        update = v.scene.subscribe(to: SceneEvents.Update.self) { [weak self] _ in
            self?.tick()
        }
        if ar {
            runTracking()
        } else {
            v.environment.background = .color(UIColor(red: 0.82, green: 0.89, blue: 1, alpha: 1))
            let origin = AnchorEntity(world: .zero)
            let camera = PerspectiveCamera()
            camera.camera.fieldOfViewInDegrees = 44
            camera.position = [0,0,0.51]
            origin.addChild(camera)
            self.camera = camera
            framed = .zero
            let light = DirectionalLight()
            light.light.intensity = 1700
            light.look(at: .zero, from: [-1,2,2], relativeTo: nil)
            origin.addChild(light)
            v.scene.addAnchor(origin)
            origin.addChild(rig)
            anchor = origin
            render(reset: true)
        }
        return v
    }

    private func tick() {
        guard let view else { return }
        let now = CACurrentMediaTime()
        if let effects, !effects.isHidden, let activeCluster {
            if effects.frame != view.bounds { effects.frame = view.bounds }
            let world = activeCluster.convert(position: flashOrigin, to: nil)
            effects.advance(now - flashStarted, origin: view.project(world))
        }
        let dt = min(0.05,max(0,now-frameTime))
        frameTime = now
        frameCamera(view)
        lab?.stepCard(dt)
        lab?.stepShop(dt)
        lab?.senses.doze(now)
        if let goal = zoomGoal {
            zoom += (goal-zoom)*Float(1-exp(-9*dt))
            if abs(goal-zoom) < 0.002 { zoom = goal; zoomGoal = nil }
            transform()
        }
        if let collision { animateCollision(collision, now) }
        stepAssembly(now)
        stepParty(now)
        if let e = heldName, let p = heldPoint, held != nil {
            aim(e,at:p,existing:looseID,now:now)
        }
        if let motion {
            motion.advance(now-motionTime)
            motionTime = now
            if motion.snapped && motion.phase == .dragging {
                // The bond gave way. The pieces leave the finger and recoil.
                pulling = nil
                gestureStart = nil
                holdAtom = nil
                lab?.tension = nil
                finishPull(motion)
            } else if motion.done { settle() }
            else {
                pose(motion)
                if motion.phase == .dragging {
                    let gain = 0.5+0.5*min(1,Double(motion.energy ?? 350)/800)
                    let x = motion.progress
                    lab?.senses.sustain(.stretch,level:Double(Bond.resistance(x))*gain,pitch:Double(x))
                }
            }
        } else if held == nil,arrival == nil,lab?.editing == true,!balls.isEmpty,
                  !UIAccessibility.isReduceMotionEnabled {
            if live == nil { startLive() }
            let heat = Float(lab?.layers.temperature ?? 0)
            let busy = heat > 0.05 || gestureStart != nil || turnStart != nil || (live?.unrest ?? 1) > 0.3
            if let live,let step = pace.step(dt,busy:busy) {
                live.heat = heat
                live.advance(step)
                applyAssembly(grounded(live.positions),final:gestureStart == nil && turnStart == nil)
            }
        }
        guard view.cameraMode == .ar, now - lastCheck > 0.12 else { return }
        lastCheck = now
        if anchor == nil {
            let ok = surface() != nil
            if lab?.ready != ok { lab?.ready = ok }
        } else if let planeID, let floorPivot, let anchor,
                  let plane = view.session.currentFrame?.anchors.first(where: { $0.identifier == planeID }) as? ARPlaneAnchor {
            // Follow height refinements on the original table only. Never chase
            // the current gaze ray or re-snap to the floor behind the table.
            let delta = plane.transform.columns.3.y - floorPivot.position(relativeTo: nil).y
            if abs(delta) > 0.0003 && abs(delta) < 0.06 {
                var p = floorPivot.position(relativeTo: anchor)
                p.y += delta * 0.36
                floorPivot.setPosition(p, relativeTo: anchor)
            }
        }
    }

    // Keep about eleven angstroms of the bench in view at any screen shape.
    private func frameCamera(_ view:ARView) {
        let size = view.bounds.size
        guard let camera,view.cameraMode == .nonAR,size != framed,size.height > 1 else { return }
        framed = size
        let half = tan(Float(22)*Float.pi/180)
        camera.position = [0,0,max(0.51,0.31/(2*half*Float(size.width/size.height)))]
    }
    private func grounded(_ points:[Int:V3]) -> [Int:V3] {
        guard let lab,lab.isAR else { return points }
        var out = points
        BondArrival.ground(&out,groups:lab.bench.parts,radii:lab.bench.sites.mapValues{$0.atom.radius},falling:true)
        return out
    }
    private func startLive(_ pose:[Int:V3] = [:],_ speed:[Int:V3] = [:]) {
        guard let lab,lab.editing,!UIAccessibility.isReduceMotionEnabled else { return }
        live = LiveBody(lab.bench,ar:lab.isAR,pose:pose,velocity:speed)
    }
    /// Redraw the bench, then let the live body carry every atom from where it
    /// was on screen, at the speed it had, to its new resting place.
    func settle() {
        guard let lab,lab.editing,anchor != nil,!UIAccessibility.isReduceMotionEnabled else { render(); return }
        let from = currentPose(), speed = motion?.velocity ?? live?.velocities ?? [:]
        render()
        let kept = from.filter{balls[$0.key] != nil}
        startLive(kept,speed)
        if let live { applyAssembly(grounded(live.positions)) }
    }
    /// A new gesture may start at any time. Finish the bookkeeping of whatever
    /// is moving, but keep the pose.
    private func takeOver() {
        if motion != nil { settle(); return }
        guard arrival != nil else { return }
        let from = currentPose()
        arrival = nil
        if let b = impactBond { impactBond = nil; impact(b) }
        startLive(from)
    }

    private func clearModels() {
        collision = nil
        reactionTable = nil
        clearHold()
        live = nil
        arrival = nil
        impactBond = nil
        spent?.removeFromParent()
        spent = nil
        if motion?.phase == .dragging {
            pulling = nil
            gestureStart = nil
            if lab?.tension != nil { lab?.tension = nil }
        }
        motion = nil
        stressView?.isHidden = true
        balls.removeAll()
        shadesByID.removeAll()
        movingLinks.removeAll()
        weakDots.removeAll()
        orbit.removeAll()
        resonanceMarks.removeAll()
        effects?.isHidden = true
        activeCluster = nil
        clusters.removeAll()
        nodes.removeAll()
        displayed.removeAll()
        rig.children.removeAll()
        shadowRoot.children.removeAll()
    }

    func runTracking() {
        guard let view, view.cameraMode == .ar else { return }
        let config = ARWorldTrackingConfiguration()
        config.planeDetection = [.horizontal]
        config.environmentTexturing = .automatic
        view.session.run(config, options: [.resetTracking, .removeExistingAnchors])
    }

    func clear() {
        update?.cancel()
        update = nil
        trace?.cancel()
        clearModels()
        stressView?.removeFromSuperview()
        stressView = nil
        magnetView?.removeFromSuperview()
        magnetView = nil
        effects?.removeFromSuperview()
        effects = nil
        floorPivot = nil
        planeID = nil
        shadowRoot.removeFromParent()
        rig.removeFromParent()
        anchor?.removeFromParent()
        anchor = nil
        if view?.cameraMode == .ar { view?.session.pause() }
    }

    func resume() {
        if let lab, lab.isAR, let v = view, v.cameraMode == .ar {
            if let config = v.session.configuration { v.session.run(config) }
            else { runTracking() }
        }
    }

    func surface(_ p: CGPoint? = nil) -> ARRaycastResult? {
        guard let v = view, v.cameraMode == .ar, v.bounds.width > 0 else { return nil }
        let screen = p ?? CGPoint(x: v.bounds.midX, y: v.bounds.midY)
        return v.raycast(from: screen, allowing: .existingPlaneGeometry, alignment: .horizontal).first
    }

    func place(_ point: CGPoint? = nil) {
        guard let lab, lab.isAR, let view else { return }
        guard let hit = surface(point) else { lab.say("Move slowly over a well-lit, textured table."); return }
        let c = hit.worldTransform.columns.3
        let foot = V3(c.x,c.y,c.z)
        let a = AnchorEntity(world: foot)
        let bearing = view.cameraTransform.translation - foot
        let pivot = Entity()
        pivot.orientation = simd_quatf(angle: atan2(bearing.x,bearing.z), axis: [0,1,0])
        rig.removeFromParent()
        anchor?.removeFromParent()
        anchor = a
        a.addChild(pivot)
        pivot.addChild(rig)
        pivot.addChild(shadowRoot)
        floorPivot = pivot
        planeID = hit.anchor?.identifier
        view.scene.addAnchor(a)
        lab.planted = true
        lab.notice = ""
        render(reset: true)
        lab.senses.play(.place)
    }

    func relocate() {
        guard let lab else { return }
        if !lab.isAR { render(reset: true); return }
        trace?.cancel()
        if lab.phase == .tracing { lab.phase = .question }
        clearModels()
        shadowRoot.removeFromParent()
        floorPivot = nil
        planeID = nil
        rig.removeFromParent()
        anchor?.removeFromParent()
        anchor = nil
        lab.ready = false
        lab.planted = false
    }

    @objc private func drag(_ gesture: UIPanGestureRecognizer) {
        guard let view, anchor != nil, lab?.phase != .tracing else { return }
        if lab?.editing == true { benchPan(gesture,view); return }
        let t = gesture.translation(in: view)
        gesture.setTranslation(.zero, in: view)
        yaw += Float(t.x) * 0.011
        // The reaction flight uses table-local heights. Keep the up axis
        // vertical in AR, including when the user rotates the set before a run.
        if lab?.experimenting != true || lab?.isAR != true {
            pitch = min(1.52,max(-1.52,pitch + Float(t.y)*0.011))
        }
        transform()
    }
    @objc private func pinch(_ gesture: UIPinchGestureRecognizer) {
        guard anchor != nil, motion?.phase != .dragging else { return }
        if gesture.state == .began { stopTouches(); takeOver(); zoomGoal = nil }
        zoom = min(2.6,max(0.45,zoom*Float(gesture.scale)))
        gesture.scale = 1
        transform()
    }
    private func transform() {
        rig.orientation = simd_quatf(angle: pitch,axis: [1,0,0]) * simd_quatf(angle: yaw,axis: [0,1,0])
        rig.scale = V3(repeating:zoom)
        rig.position = .zero
        guard lab?.isAR == true else { return }
        let rotation = rig.orientation
        let up = rotation.inverse.act(V3(0,1,0))
        shadowRoot.scale = V3(repeating:zoom)
        for group in clusters {
            let lift = ContactSphere.lift(group.atoms, up:up)
            group.node.position = up * lift
            for (atom,shadow) in zip(group.atoms,group.shadows) {
                let q = rotation.act(atom.center)
                let gap = max(0,q.y + lift - atom.radius)
                shadow.position = [q.x,0.00045,q.z]
                let spread = 3.9*atom.radius + gap*0.56
                shadow.scale = [spread,1,spread]
                let bucket = min(6,Int(gap / max(0.001,atom.radius*0.6)))
                shadow.isEnabled = bucket < 6
                if shadow.name != String(bucket), bucket < shadowMaterials.count {
                    shadow.name = String(bucket)
                    shadow.model?.materials = [shadowMaterials[bucket]]
                }
            }
            // A pending atom is a hint, never a physical support point.
            if let ghost = group.guide, let site = group.next {
                let h = rotation.act(site.center).y + lift - site.radius
                ghost.position = site.center + up * max(0,-h)
            }
        }
    }
    @objc private func tap(_ g: UITapGestureRecognizer) {
        guard let lab, let view else { return }
        let p = g.location(in: view)
        if !lab.active { place(p); return }
        if lab.editing {
            takeOver()
            if lab.tool == .free {
                let atom = hit(p)
                lab.inspect(atom:atom,bond:atom == nil ? bondUnder(p) : nil)
                return
            }
            lab.showElements = false
            lab.pick(hit(p))
            return
        }
        guard let item = view.entity(at: p) else { return }
        if item.name == "next" { lab.addAtom(); return }
        if lab.experimenting, let table = reactionTable {
            guard lab.phase != .tracing, item.name.hasPrefix("a"),
                  let i = Int(item.name.dropFirst()), let site = table.before.sites[i] else { return }
            lab.tracked = lab.tracked == i ? nil : i
            render()
            if lab.tracked != nil {
                let destination = lab.phase == .products ? " → " + (table.destinations[i] ?? "") : ""
                lab.say(site.atom.title + " · " + (table.sources[i] ?? "") + destination)
            }
        } else if lab.mode == .react && lab.phase == .question {
            if item.name == "source" { lab.answer(true) }
            else if item.name == "other" { lab.answer(false) }
            else { lab.say("Pick a gold carbon atom.") }
        } else if !item.name.isEmpty { lab.say(item.name,seconds:1.35) }
    }

    private lazy var shadowMesh = MeshResource.generatePlane(width:1,depth:1)
    private lazy var shadowMaterials: [UnlitMaterial] = {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let bitmap = UIGraphicsImageRenderer(size:CGSize(width:96,height:96),format:format).image { renderer in
            let colors = [UIColor.black.withAlphaComponent(0.64).cgColor,
                          UIColor.black.withAlphaComponent(0.23).cgColor,
                          UIColor.black.withAlphaComponent(0.0).cgColor]
            guard let g = CGGradient(colorsSpace:CGColorSpaceCreateDeviceRGB(),
                                     colors:colors as CFArray,locations:[0,0.39,1]) else { return }
            let center = CGPoint(x:48,y:48)
            renderer.cgContext.drawRadialGradient(g,startCenter:center,startRadius:0,
                                                   endCenter:center,endRadius:48,options:[])
        }
        guard let image = bitmap.cgImage, let texture = try? TextureResource.generate(
            from:image,options:.init(semantic:.color)) else { return [] }
        return [Float(0.82),0.46,0.28,0.17,0.10,0.06].map { alpha in
            var m = UnlitMaterial()
            m.color = .init(tint:.white,texture:.init(texture))
            m.blending = .transparent(opacity:.init(floatLiteral:alpha))
            return m
        }
    }()

    private func sphere(in node: Entity, _ point: V3, radius: Float, color: UIColor, text: String,
                        glow: Bool = false, hit: Bool = true) -> ModelEntity {
        let mesh = meshes[radius] ?? MeshResource.generateSphere(radius: radius)
        meshes[radius] = mesh
        let material: any RealityKit.Material
        if glow { material = UnlitMaterial(color:color) }
        else { material = SimpleMaterial(color:color,roughness:0.26,isMetallic:false) }
        let ball = ModelEntity(mesh:mesh, materials:[material])
        ball.position = point
        ball.name = text
        if hit { ball.collision = CollisionComponent(shapes:[.generateSphere(radius:radius)]) }
        node.addChild(ball)
        return ball
    }

    private lazy var rodMesh:MeshResource = {
        if #available(iOS 18.0, *) { return .generateCylinder(height:1,radius:1) }
        return .generateBox(size:V3(2,1,2),cornerRadius:0.35)
    }()

    @discardableResult
    private func link(in node: Entity, _ a: V3, _ b: V3, scale: Float, order: Int) -> [ModelEntity] {
        var rods = [ModelEntity]()
        guard simd_length(b-a) > 0.00001 else { return [] }
        let axis = simd_normalize(b-a)
        let side = simd_normalize(simd_cross(axis, abs(axis.z) < 0.91 ? V3(0,0,1) : V3(0,1,0)))
        let r = scale * (order > 1 ? 0.069 : 0.11)
        let material = SimpleMaterial(color:UIColor(white:0.72,alpha:1),roughness:0.38,isMetallic:true)
        for i in 0..<order {
            let body = ModelEntity(mesh:rodMesh,materials:[material])
            body.scale = [r,simd_length(b-a),r]
            body.position = (a+b)*0.5 + (Float(i)-Float(order-1)*0.5)*3.2*r*side
            body.orientation = simd_quatf(from:[0,1,0],to:axis)
            node.addChild(body)
            rods.append(body)
        }
        return rods
    }

    @discardableResult
    private func draw(_ m: Structure, center: V3, scale: Float, count: Int? = nil,
                      quiz: Bool = false, product: Bool = false) -> [Int:V3] {
        let node = Entity()
        rig.addChild(node)
        activeCluster = node
        var atoms = [ContactSphere]()
        var shadows = [ModelEntity]()
        var guide: ModelEntity?
        var next: ContactSphere?
        var map = [Int:V3]()
        let total = count ?? m.atoms.count
        for (i,a) in m.atoms.enumerated() where i < total {
            let point = center + a.position*scale
            map[i] = point
            let carbon = a.e == "C" && (quiz || product)
            let name = quiz && carbon ? (m.id == 3 ? "source" : "other") : a.title
            atoms.append(ContactSphere(center:point,radius:a.radius*scale))
            if lab?.isAR == true, let material = shadowMaterials.first {
                let shade = ModelEntity(mesh:shadowMesh,materials:[material])
                shadowRoot.addChild(shade)
                shadows.append(shade)
            }
            _ = sphere(in:node,point, radius:a.radius*scale, color:carbon ? gold : (colors[a.e] ?? .gray), text:name)
        }
        for b in m.bonds {
            if let a = map[b.a], let end = map[b.b] { link(in:node,a,end,scale:scale,order:b.order) }
        }
        if total < m.atoms.count {
            let a = m.atoms[total]
            let ghost = sphere(in:node,center + a.position*scale,radius:a.radius*scale,
                               color:.systemCyan,text:"next",glow:true)
            guide = ghost
            next = ContactSphere(center: ghost.position,radius:a.radius*scale)
            ghost.collision = CollisionComponent(shapes:[.generateSphere(radius:max(0.016,a.radius*scale))])
        }
        clusters.append(Cluster(node: node,atoms:atoms,shadows:shadows,guide:guide,next:next))
        return map
    }

    func render(reset: Bool = false) {
        guard let lab, anchor != nil else { return }
        trace?.cancel()
        clearModels()
        if reset { gestureStart = nil; zoomGoal = nil; pulling = nil; zoom=1; yaw = lab.mode == .react ? 0 : -0.34; pitch = lab.isAR ? -0.32 : 0.20 }
        defer { transform() }
        if lab.editing {
            yaw = 0
            pitch = 0
            drawBench(lab.bench)
        } else if lab.mode != .react {
            let m = lab.structure
            positions = draw(m,center:.zero,scale:0.235/m.diameter,count:lab.mode == .build ? lab.count : nil)
        } else if lab.experimenting {
            let table = ReactionTable(lab.trial)
            reactionTable = table
            if reset { zoom = table.scale }
            pitch = lab.isAR ? 0 : pitch
            drawBench(lab.phase == .products ? table.after : table.before)
        } else if lab.phase == .products {
            draw(lab.catalog[10],center:[-0.076,-0.027,0],scale:0.019)
            draw(lab.catalog[2],center:[0.074,-0.027,0],scale:0.025)
            draw(lab.catalog[9],center:lab.isAR ? [0,0,-0.080] : [0,0.048,0],scale:0.030,product:true)
        } else {
            draw(lab.catalog[0],center:[-0.069,0,0],scale:0.022,quiz:true)
            positions = draw(lab.catalog[3],center:[0.070,0,0],scale:0.026,quiz:true)
        }
    }

    func burst(at index: Int, energy: Int) {
        guard let lab, let effects, let end = positions[index],
              let bond = lab.structure.bonds.first(where: { $0.b == index }),
              let start = positions[bond.a] else { return }
        // Project the actual bond midpoint so even end-on bonds remain readable.
        flashOrigin = (start + end) * 0.5
        flashStarted = CACurrentMediaTime()
        effects.start(profile:BurstProfile(energy))
        tick()
    }
    func react() {
        guard let source = rig.findEntity(named:"source") else { lab?.phase = .question; return }
        let reduce = UIAccessibility.isReduceMotionEnabled
        var end = source.transform
        end.translation = [0,0.048,0]
        if lab?.isAR == true, let gas = lab?.catalog[9] {
            let center = V3(0,0,-0.080)
            let atoms = gas.atoms.map { ContactSphere(center:center + $0.position*0.030,radius:$0.radius*0.030) }
            let up = rig.orientation.inverse.act(V3(0,1,0))
            end.translation = center + up * ContactSphere.lift(atoms,up:up)
        }
        if !reduce { source.move(to:end,relativeTo:rig,duration:1.25,timingFunction:.easeInOut) }
        trace = Task { [weak self] in
            try? await Task.sleep(for:.milliseconds(reduce ? 1 : 1250))
            guard !Task.isCancelled, let self, let lab=self.lab else { return }
            lab.phase = .products
            self.render()
            lab.senses.play(.bond(order:2,energy:614))
        }
    }
}

/// A transparent camera-facing pass keeps the burst visible even when a sphere
/// hides the new bond. Its center is reprojected on each RealityKit frame.
@MainActor
private final class BondFlare: UIView {
    private struct Ray {
        let dx, dy, speed, delay, width: CGFloat
        let accent: Bool
    }
    private var rays = [Ray]()
    private var profile = BurstProfile(347)
    private var centerPoint: CGPoint?
    private var elapsed: CGFloat = 0
    private var reduced = false
    private var hot = UIColor.orange
    private var edge = UIColor.red
    private var light = UIColor.yellow
    private var glow: CGGradient?

    func start(profile: BurstProfile) {
        self.profile = profile
        reduced = UIAccessibility.isReduceMotionEnabled
        elapsed = 0
        centerPoint = nil
        switch profile.waves {
        case 3:
            edge = UIColor(red:0.28,green:0.07,blue:0.96,alpha:1)
            hot = UIColor(red:0.22,green:0.64,blue:1,alpha:1)
            light = UIColor(red:0.62,green:1,blue:1,alpha:1)
        case 2:
            edge = UIColor(red:0.92,green:0.08,blue:0.22,alpha:1)
            hot = UIColor(red:1,green:0.33,blue:0.07,alpha:1)
            light = UIColor(red:1,green:0.93,blue:0.43,alpha:1)
        default:
            edge = UIColor(red:0.89,green:0.27,blue:0.02,alpha:1)
            hot = UIColor(red:1,green:0.65,blue:0.015,alpha:1)
            light = UIColor(red:1,green:0.96,blue:0.58,alpha:1)
        }
        let colors = [UIColor.white.cgColor,light.cgColor,
                      hot.withAlphaComponent(0.65).cgColor,edge.withAlphaComponent(0.0).cgColor]
        glow = CGGradient(colorsSpace:CGColorSpaceCreateDeviceRGB(),colors:colors as CFArray,
                          locations:[0,0.18,0.41,1])
        rays = (0..<profile.rays).map { i in
            let angle = CGFloat(i)*2.39996323 + CGFloat.random(in:-0.06...0.06)
            return Ray(dx:cos(angle),dy:sin(angle),speed:.random(in:0.44...1.10),
                       delay:i%3 == 0 ? .random(in:0.06...0.28) : .random(in:0...0.07),
                       width:.random(in:0.9...2.3),accent:i%4 == 0)
        }
        isHidden = false
    }

    func advance(_ time: TimeInterval, origin: CGPoint?) {
        let duration = reduced ? 0.5 : profile.duration
        if time >= duration {
            isHidden = true
            return
        }
        centerPoint = origin
        elapsed = CGFloat(max(0,time) / duration)
        setNeedsDisplay()
    }

    override func draw(_ rect: CGRect) {
        guard let c = UIGraphicsGetCurrentContext(), let origin = centerPoint else { return }
        c.translateBy(x:origin.x,y:origin.y)
        c.setLineCap(.round)
        let power = CGFloat(profile.strength)
        let radius = min(228,max(72,min(bounds.width,bounds.height)*CGFloat(profile.reach)))
        let t = elapsed
        if reduced {
            c.setStrokeColor(edge.withAlphaComponent(0.85).cgColor)
            c.setLineWidth(3 + 3*power)
            let r = 24 + 14*power
            c.strokeEllipse(in:CGRect(x:-r,y:-r,width:2*r,height:2*r))
            return
        }
        // Concentric shock fronts with a saturated edge for bright tabletops.
        for i in 0..<profile.waves {
            let age = (t-CGFloat(i)*0.115)/0.68
            guard age >= 0 && age < 1 else { continue }
            let r = 7 + (1 - (1-age)*(1-age))*radius*0.85
            let ring = CGRect(x:-r,y:-r,width:2*r,height:2*r)
            c.setAlpha(0.76*(1-age))
            c.setStrokeColor(edge.cgColor)
            c.setLineWidth((5+5*power)*(1-age)+1)
            c.strokeEllipse(in:ring)
            c.setStrokeColor(light.cgColor)
            c.setLineWidth((2+power)*(1-age)+0.6)
            c.strokeEllipse(in:ring)
        }
        for ray in rays {
            let age = (t-ray.delay)/(1-ray.delay)
            guard age >= 0 && age < 1 else { continue }
            let distance = radius*ray.speed*(1-pow(1-age,3))
            let length = (7 + 19*power)*ray.speed*pow(1-age,2)
            let drop = radius*0.25*age*age*ray.speed
            let tip = CGPoint(x:ray.dx*distance,y:ray.dy*distance+drop)
            let tail = CGPoint(x:tip.x-ray.dx*length,y:tip.y-ray.dy*length)
            let thickness = ray.width*(1+0.85*power)*(1-0.6*age)
            let opacity = min(1,(1-age)*1.8)
            c.setAlpha(0.78*opacity)
            c.setStrokeColor((ray.accent ? hot : edge).cgColor)
            c.setLineWidth(thickness*2.1)
            c.move(to:tail); c.addLine(to:tip); c.strokePath()
            c.setAlpha(opacity)
            c.setStrokeColor((ray.accent ? UIColor.white : light).cgColor)
            c.setLineWidth(thickness)
            c.move(to:tail); c.addLine(to:tip); c.strokePath()
        }
        if t < 0.53, let glow {
            let r = radius * (0.33 + 0.17*power) * (1 - t)
            c.setAlpha(1-t/0.53)
            c.drawRadialGradient(glow,startCenter:.zero,startRadius:0,endCenter:.zero,endRadius:r,options:[])
        }
    }
}

// MARK: - Sandbox renderer
extension LabScene {
    private func drawBench(_ g:Bench) {
        guard let lab else { return }
        let experiment = lab.experimenting
        var layers = experiment ? Layers() : lab.layers
        if experiment { layers.hydrogen = false }
        let marked = lab.marked
        let extra:[String:UIColor] = ["Cl":.systemGreen,"F":.systemMint,"S":.systemYellow,"Br":.brown,"I":.purple]
        var world = [Int:V3]()
        let components = g.parts
        for ids in components {
            let node = Entity()
            rig.addChild(node)
            let center = g.center(ids)
            let origin = lab.isAR ? V3(center.x,0,-center.y) : center
            var contacts = [ContactSphere](), shades = [ModelEntity]()
            for i in ids {
                let s = g.sites[i]!
                let p = (origin + (s.p-center))*unit
                displayed[i] = p
                nodes[i] = node
                let radius = s.atom.radius*unit
                contacts.append(ContactSphere(center:p,radius:radius))
                if lab.isAR,let material = shadowMaterials.first {
                    let sh = recycledShadows[i] ?? ModelEntity(mesh:shadowMesh,materials:[material])
                    shadowRoot.addChild(sh)
                    shades.append(sh)
                    shadesByID[i] = sh
                }
                var tint = colors[s.element] ?? extra[s.element] ?? .gray
                if layers.polarity {
                    let delta = g.neighbors(i).reduce(Float.zero){$0 + s.chi - g.sites[$1]!.chi}
                    tint = abs(delta) < 0.15 ? .systemGray : delta > 0 ? .systemPink : .systemTeal
                }
                let ball:ModelEntity
                if let prior = recycledAtoms[i] {
                    ball = prior
                    node.addChild(ball)
                    ball.position = p
                    ball.scale = .one
                    ball.isEnabled = true
                    ball.name = "a\(i)"
                    ball.model?.materials = [SimpleMaterial(color:tint,roughness:0.26,isMetallic:false)]
                } else {
                    ball = sphere(in:node,p,radius:radius,color:tint,text:"a\(i)")
                }
                balls[i] = ball
                ball.collision = CollisionComponent(shapes:[.generateSphere(radius:radius*1.12)])
                if marked.contains(i) || (experiment && lab.tracked == i) {
                    let color: UIColor = experiment ? gold : .systemCyan
                    let glow = sphere(in:node,p,radius:radius*1.13,color:color,text:"",glow:true,hit:false)
                    glow.model?.materials = [SimpleMaterial(color:color.withAlphaComponent(0.38),roughness:1,isMetallic:false)]
                    orbit.append((i,glow,.zero))
                    for k in 0..<26 {
                        let t = Float(k)*2*Float.pi/26
                        let offset = V3(cos(t),sin(t),0)*radius*1.23
                        let bead = sphere(in:node,p+offset,radius:0.00125,color:color,text:"",glow:true,hit:false)
                        orbit.append((i,bead,offset))
                    }
                }
                if i == g.selected && !marked.contains(i) {
                    // Dotted orbits keep the selected atom visible from any direction.
                    let halo = Entity()
                    halo.position = p
                    node.addChild(halo)
                    orbit.append((i,halo,.zero))
                    for k in 0..<18 {
                        let t = Float(k)*2*Float.pi/18
                        let v = V3(cos(t),sin(t),0)
                        _ = sphere(in:halo,v*radius*1.27,radius:0.00132,color:gold,text:"",glow:true,hit:false)
                        if lab.isAR {
                            _ = sphere(in:halo,V3(v.x,0,v.y)*radius*1.27,radius:0.00125,color:gold,text:"",glow:true,hit:false)
                        }
                    }
                }
                if layers.pairs {
                    var dirs = [V3]()
                    for _ in 0..<s.lonePairs {
                        let direction = g.direction(i,additional:dirs)
                        dirs.append(direction)
                        let axis = abs(direction.y) < 0.9 ? V3(0,1,0) : V3(1,0,0)
                        let side = simd_normalize(simd_cross(direction,axis))
                        for sign:Float in [-1,1] {
                            let at = p + direction*unit*0.69 + side*sign*0.0027
                            let cloud = sphere(in:node,at,radius:0.00235,color:.systemIndigo,text:"",glow:true,hit:false)
                            orbit.append((i,cloud,at-p))
                            cloud.scale = [1,1.25,1]
                        }
                    }
                }
            }
            for b in g.edges where ids.contains(b.a) {
                let a = displayed[b.a]!, end = displayed[b.b]!
                let resonance = layers.resonance && g.delocalized(b)
                let count = resonance ? 1 : b.order
                let rods:[ModelEntity]
                if let prior = recycledRods[[b.a,b.b]], prior.count == count {
                    rods = prior
                    for rod in rods { node.addChild(rod) }
                    align(rods,a,end)
                } else { rods = link(in:node,a,end,scale:unit,order:count) }
                movingLinks.append((b,rods))
                if layers.polarity {
                    // A short dotted density cue follows the more electronegative
                    // end of this particular bond, including when net pulls cancel.
                    let diff = g.sites[b.a]!.chi - g.sites[b.b]!.chi
                    if abs(diff) >= 0.15 {
                        let id = diff > 0 ? b.a : b.b
                        let v = displayed[b.other(id)]! - displayed[id]!
                        let axis = simd_length(v) > 0.0001 ? simd_normalize(v) : V3(1,0,0)
                        let side = simd_normalize(simd_cross(axis,abs(axis.z) < 0.9 ? V3(0,0,1) : V3(0,1,0)))
                        let up = simd_cross(axis,side)
                        let n = min(10,3+Int(abs(diff)*4))
                        for k in 0..<n {
                            let t = 2*Float.pi*Float(k)/Float(n)
                            let offset = axis * (g.sites[id]!.atom.radius * unit) + (cos(t)*side + sin(t)*up)*0.006
                            let dot = sphere(in:node,displayed[id]!+offset,radius:0.00145,color:.systemPink,text:"",glow:true,hit:false)
                            orbit.append((id,dot,offset))
                        }
                    }
                }
                if resonance {
                    let axis = simd_normalize(end-a)
                    let side = simd_normalize(simd_cross(axis,abs(axis.z) < 0.9 ? V3(0,0,1) : V3(0,1,0))) * 0.006
                    for n in 2...6 {
                        resonanceMarks.append(sphere(in:node,a+(end-a)*Float(n)/8+side,radius:0.0017,color:.systemPurple,text:"",glow:true,hit:false))
                    }
                }
            }
            clusters.append(Cluster(node:node,atoms:contacts,shadows:shades,guide:nil,next:nil))
            let lift = lab.isAR ? ContactSphere.lift(contacts,up:[0,1,0]) : 0
            for i in ids { world[i] = displayed[i]! + V3(0,lift,0) }
        }
        if layers.hydrogen && components.count > 1 {
            let contacts = Entity()
            contacts.name = "hydrogenContacts"
            rig.addChild(contacts)
            contactMarks = contacts
            for (i,s) in g.sites where s.element == "H" {
                guard let donor = g.neighbors(i).first, ["O","N","F"].contains(g.sites[donor]!.element) else { continue }
                let h = world[i]!, direction = simd_normalize(h-world[donor]!)
                for (j,acceptor) in g.sites where nodes[i] !== nodes[j] && ["O","N","F"].contains(acceptor.element) {
                    let v = world[j]!-h
                    let d = simd_length(v)/unit
                    guard (1.35...2.55).contains(d), simd_dot(direction,simd_normalize(v)) > 0.68 else { continue }
                    for n in 3...8 {
                        _ = sphere(in:contacts,h+v*Float(n)/11,radius:0.00155,color:.systemTeal,text:"",glow:true,hit:false)
                    }
                }
            }
        }
    }
    private func screen(_ id:Int) -> CGPoint? {
        guard let p = displayed[id], let n = nodes[id] else { return nil }
        return view?.project(n.convert(position:p,to:nil))
    }
    private func hit(_ p:CGPoint) -> Int? {
        if let name = view?.entity(at:p)?.name, name.hasPrefix("a"),let i = Int(name.dropFirst()), displayed[i] != nil { return i }
        var nearest:Int?, best:CGFloat = 22
        for i in displayed.keys {
            guard let q = screen(i) else { continue }
            let d = hypot(q.x-p.x,q.y-p.y)
            if d < best { nearest = i; best = d }
        }
        return nearest
    }
    private func plane(_ p:CGPoint,height:Float = 0,depth:Float = 0) -> V3? {
        guard let ray = view?.ray(through:p) else { return nil }
        let o = rig.convert(position:ray.origin,from:nil)
        let d = rig.convert(direction:ray.direction,from:nil)
        let ar = lab?.isAR == true
        let axis = ar ? 1 : 2
        guard abs(d[axis]) > 0.001 else { return nil }
        let t = ((ar ? height : depth)*unit-o[axis])/d[axis]
        guard t > 0 else { return nil }
        let v = (o + d*t)/unit
        return V3(v.x,ar ? -v.z : v.y,0)
    }
    private func benchPan(_ pan:UIPanGestureRecognizer,_ view:ARView) {
        guard let lab else { return }
        let p = pan.location(in:view), t = pan.translation(in:view)
        if pan.state == .began {
            takeOver()
            startPoint = CGPoint(x:p.x-t.x,y:p.y-t.y)
            grabbed = hit(startPoint) ?? (lab.tool == .pull ? nil : hitBond(startPoint,lab.bench))
            gestureStart = lab.bench
            pulling = nil
            lastValid = .zero
            blocked = false
            lastTurn = simd_quatf(angle:0,axis:[0,1,0])
            lab.notice = ""
            guard let i = grabbed else { return }
            if lab.tool == .pull {
                let g = lab.bench, ns = g.neighbors(i)
                guard let j = (g.selected.flatMap{ns.contains($0) ? $0 : nil}) ?? (ns.count == 1 ? ns.first : nil) else {
                    lab.say("Tap the other end of the bond first.")
                    gestureStart = nil
                    return
                }
                if !beginPull(i,from:j) { gestureStart = nil }
            } else { lab.senses.play(.pickup) }
            return
        }
        guard let original = gestureStart else { return }
        let end = pan.state == .ended
        if !end && pan.state != .changed {
            gestureStart = nil
            lab.tension = nil
            if gestureFlight != nil { cancelAtom() } else { settle() }
            return
        }
        if end { gestureStart = nil }
        if pulling != nil { drivePull(p); if end { endPull() }; return }
        var g = original
        guard let i = grabbed else {
            let ids = g.focus.isEmpty || g.grouped ? g.sites.keys.sorted() : g.focus
            let q = simd_quatf(angle:Float(t.x)*0.011,axis:[0,1,0]) * simd_quatf(angle:Float(t.y)*0.011,axis:[1,0,0])
            spin(g,ids,q,end:end)
            return
        }
        guard let atom = g.sites[i] else { return }
        g.selected = i
        let ids = g.grouped ? g.sites.keys.sorted() : g.focus
        if lab.tool.places && !g.grouped && ids.count == 1 {
            if end { releaseAtom(atom.element,at:p,existing:i) }
            else { previewAtom(atom.element,at:p,existing:i) }
            return
        }
        var delta = V3(Float(t.x),-Float(t.y),0) * (0.025/zoom)
        // Drag in the plane of the touched atom, so it stays under the finger.
        let level = PullDynamics.world(original,ar:lab.isAR)[i] ?? .zero
        if let a = plane(startPoint,height:level.y,depth:level.z),let b = plane(p,height:level.y,depth:level.z),
           simd_length(b-a) < 30 { delta = b-a }
        // Go as far as the neighbors allow, then lean against them.
        var lean = V3.zero, ok = false
        for share:Float in [1,0.5,0.25] {
            var trial = original
            let d = lastValid+(delta-lastValid)*share
            if trial.move(ids,by:d,avoid:lab.layers.steric) { lastValid = d; ok = share == 1; break }
        }
        if ok { blocked = false }
        else {
            let rest = delta-lastValid, n = simd_length(rest)
            if n > 0.01 { lean = rest/n*min(0.24,0.12*n) }
            if !blocked && n > 0.12 { blocked = true; lab.senses.play(.reject) }
        }
        if end {
            g.shift(ids,lastValid)
            lab.update(g)
            return
        }
        if let live {
            g.shift(ids,lastValid+lean)
            live.follow(PullDynamics.world(g,ar:lab.isAR),lead:i)
        } else { slide(ids,by:lastValid,ar:lab.isAR) }
    }
    // Turn the resting shape under the fingers without rebuilding the scene.
    private func spin(_ original:Bench,_ ids:[Int],_ q:simd_quatf,end:Bool) {
        guard let lab,!ids.isEmpty else { return }
        var g = original
        let c = g.center(ids)
        g.rotate(ids,q)
        if let live {
            live.follow(PullDynamics.world(g,ar:lab.isAR),lead:nil,carry:0.93)
            let change = q*lastTurn.inverse, moving = Set(ids)
            lastTurn = q
            for n in orbit.indices where moving.contains(orbit[n].0) { orbit[n].2 = change.act(orbit[n].2) }
        } else if !end { clearModels(); drawBench(g); transform() }
        if end { lab.turn(g,ids,q,about:c) }
    }

    // MARK: Stretching a bond
    private func beginPull(_ i:Int,from j:Int) -> Bool {
        guard let lab,let edge = lab.bench.edge(i,j) else { return false }
        let bond = Bond(a:j,b:i,order:edge.order)
        guard let dynamics = PullDynamics(lab.bench,edge:bond,ar:lab.isAR,path:lab.electrons) else { return false }
        dynamics.animateGrip = !UIAccessibility.isReduceMotionEnabled
        dynamics.adopt(currentPose(),live?.velocities ?? [:])
        live = nil
        pulling = bond
        motion = dynamics
        motionTime = CACurrentMediaTime()
        pullAxis = .zero
        if let a = screen(j), let b = screen(i) {
            let len = hypot(b.x-a.x,b.y-a.y)
            if len > 14 { pullAxis = CGPoint(x:(b.x-a.x)/len,y:(b.y-a.y)/len) }
        }
        effects?.isHidden = true
        pose(dynamics)
        return true
    }
    private func drivePull(_ p:CGPoint) {
        guard let lab,let b = pulling,let physics = motion else { return }
        let x = p.x-startPoint.x, y = p.y-startPoint.y
        var delta = V3(Float(x),-Float(y),0) * (0.025/zoom)
        if let a = plane(startPoint),let c = plane(p),simd_length(c-a) < 30 { delta = c-a }
        let travel = pullAxis == .zero ? hypot(x,y) : max(0,x*pullAxis.x+y*pullAxis.y)
        let progress = min(1,Float(travel)/b.pullDistance(lab.bench))
        physics.drive(progress,along:lab.isAR ? V3(delta.x,0,-delta.y) : delta)
        guard let from = lab.bench.sites[b.a],let to = lab.bench.sites[b.b] else { return }
        lab.tension = Tension(name:from.element+b.symbol+to.element,energy:physics.energy,progress:Double(progress))
    }
    private func endPull() {
        lab?.tension = nil
        guard pulling != nil,let physics = motion else { return }
        pulling = nil
        finishPull(physics)
    }
}

// MARK: - Hands: one set of gestures, no modes
extension LabScene: UIGestureRecognizerDelegate {
    func gestureRecognizer(_ a:UIGestureRecognizer,shouldRecognizeSimultaneouslyWith b:UIGestureRecognizer) -> Bool {
        func pair(_ x:UIGestureRecognizer) -> Bool { x is UIPinchGestureRecognizer || x is UIRotationGestureRecognizer }
        return pair(a) && pair(b)
    }
    // A second finger turns a drag into a pinch or twist.
    private func stopTouches() {
        for g in [panner,holder] as [UIGestureRecognizer?] {
            if let g,g.state == .began || g.state == .changed { g.isEnabled = false; g.isEnabled = true }
        }
    }
    private func bondUnder(_ p:CGPoint) -> Bond? {
        guard let g = lab?.bench,let i = hitBond(p,g),let a = screen(i) else { return nil }
        // hitBond names the nearer end. Find which of its bonds is under the touch.
        var best:CGFloat = 24, found:Bond?
        for b in g.edges where b.has(i) {
            guard let c = screen(b.other(i)) else { continue }
            let x = c.x-a.x, y = c.y-a.y
            let t = max(0,min(1,((p.x-a.x)*x+(p.y-a.y)*y)/max(1,x*x+y*y)))
            let d = hypot(p.x-a.x-t*x,p.y-a.y-t*y)
            if d < best { best = d; found = b }
        }
        return found
    }
    @objc private func twist(_ gesture:UIRotationGestureRecognizer) {
        guard let lab,anchor != nil,lab.active,lab.phase != .tracing,motion?.phase != .dragging else { return }
        if !lab.editing {
            yaw -= Float(gesture.rotation)
            gesture.rotation = 0
            transform()
            return
        }
        if gesture.state == .began {
            stopTouches()
            takeOver()
            turnStart = lab.bench
            lastTurn = simd_quatf(angle:0,axis:[0,1,0])
        }
        guard let original = turnStart else { return }
        let end = gesture.state == .ended || gesture.state == .cancelled || gesture.state == .failed
        if end { turnStart = nil }
        let ids = original.focus.isEmpty || original.grouped ? original.sites.keys.sorted() : original.focus
        let q = simd_quatf(angle:-Float(gesture.rotation),axis:lab.isAR ? [0,1,0] : [0,0,1])
        spin(original,ids,q,end:end)
    }
    @objc private func doubleTap(_ gesture:UITapGestureRecognizer) {
        guard let lab,let view,lab.editing,lab.active,lab.tool == .free else { return }
        let p = gesture.location(in:view)
        guard let i = hit(p) ?? hitBond(p,lab.bench) else { return }
        let ids = lab.bench.fragment(i)
        if !lab.isAR {
            let c = lab.bench.center(ids)
            let r = ids.map{simd_distance(lab.bench.sites[$0]!.p,c)+lab.bench.sites[$0]!.atom.radius}.max() ?? 1
            let half = tan(Float(22)*Float.pi/180)*(camera?.position.z ?? 0.51)*Float(view.bounds.width/max(1,view.bounds.height))
            zoomGoal = min(2.2,max(0.6,0.62*half/(r*unit)))
        }
        lab.recenter(on:ids)
    }
    @objc private func hold(_ gesture:UILongPressGestureRecognizer) {
        guard let lab,let view,lab.editing,lab.active,lab.tool == .free,anchor != nil else { return }
        let p = gesture.location(in:view)
        switch gesture.state {
        case .began:
            takeOver()
            startPoint = p
            holdAtom = hit(p) ?? hitBond(p,lab.bench)
            guard let i = holdAtom else {
                guard !lab.solving else { return }
                lab.showElements = true
                lab.senses.play(.pickup)
                return
            }
            lab.showElements = false
            lab.senses.play(.latch)
            balls[i]?.scale = V3(repeating:1.14)
        case .changed:
            guard let i = holdAtom,let site = lab.bench.sites[i] else { return }
            if pulling != nil { drivePull(p); return }
            let ns = lab.bench.neighbors(i)
            if ns.isEmpty { previewAtom(site.element,at:p,existing:i); return }
            let drag = SIMD2<Float>(Float(p.x-startPoint.x),Float(p.y-startPoint.y))
            guard hypot(p.x-startPoint.x,p.y-startPoint.y) > 7,let at = screen(i) else { return }
            let options = ns.compactMap { j -> (id:Int,away:SIMD2<Float>)? in
                guard let q = screen(j) else { return nil }
                return (j,SIMD2<Float>(Float(at.x-q.x),Float(at.y-q.y)))
            }
            if let j = Grip.anchor(drag,options) {
                balls[i]?.scale = .one
                if beginPull(i,from:j) { drivePull(p) } else { holdAtom = nil }
            }
        case .ended,.cancelled,.failed:
            guard let i = holdAtom else { return }
            holdAtom = nil
            balls[i]?.scale = .one
            if pulling != nil {
                if gesture.state == .ended { drivePull(p); endPull() } else { cancelPull() }
            } else if gestureFlight != nil,let site = lab.bench.sites[i] {
                if gesture.state == .ended { releaseAtom(site.element,at:p,existing:i) } else { cancelAtom() }
            }
        default: break
        }
    }
}

// MARK: - One-finger interaction
extension LabScene {
    private func hitBond(_ p:CGPoint,_ g:Bench) -> Int? {
        var best:CGFloat = 20, result:Int?
        for b in g.edges {
            guard let a = screen(b.a),let c = screen(b.b) else { continue }
            let x = c.x-a.x, y = c.y-a.y
            let t = max(0,min(1,((p.x-a.x)*x+(p.y-a.y)*y)/max(1,x*x+y*y)))
            let d = hypot(p.x-a.x-t*x,p.y-a.y-t*y)
            if d < best { best = d; result = t < 0.5 ? b.a : b.b }
        }
        return result
    }
    // Move the existing objects and their shadows together. Refresh contacts on release.
    private func slide(_ ids:[Int],by delta:V3,ar:Bool) {
        let offset = (ar ? V3(delta.x,0,-delta.y) : delta)*unit
        contactMarks?.isEnabled = false
        let active = Set(ids.compactMap{nodes[$0]}.map{ObjectIdentifier($0)})
        for c in clusters where active.contains(ObjectIdentifier(c.node)) {
            c.node.scale = .one
            c.node.position = offset
            if ar {
                c.node.position.y = ContactSphere.lift(c.atoms,up:[0,1,0])
                for (a,s) in zip(c.atoms,c.shadows) {
                    s.position = V3(a.center.x,0.00045,a.center.z)+offset
                }
            }
        }
    }
    private func hideLoose(_ hide:Bool) {
        guard let id = looseID else { return }
        nodes[id]?.isEnabled = !hide
        if let c = clusters.first(where:{$0.node === nodes[id]}) {
            for shade in c.shadows { shade.isEnabled = !hide }
        }
    }
    private func clearHold() {
        if gestureFlight != nil || motion != nil { lab?.senses.rest() }
        gestureFlight = nil
        hideLoose(false)
        held?.removeFromParent()
        held = nil
        heldPoint = nil
        heldName = nil
        magnetView?.isHidden = true
        lock = nil
        lockedOut = nil
        staged = nil
        looseID = nil
        freePosition = nil
    }
    private func pixelRadius(_ id:Int) -> CGFloat {
        guard let view,let n = nodes[id],let p = displayed[id],let site = lab?.bench.sites[id],
              let q = screen(id) else { return 18 }
        let center = n.convert(position:p,to:nil)
        let right = view.cameraTransform.rotation.act(V3(1,0,0))
        guard let side = view.project(center+right*(site.atom.radius*unit*zoom)) else { return 18 }
        return min(100,max(9,hypot(q.x-side.x,q.y-side.y)))
    }

}

@MainActor
private final class MagnetHUD:UIView {
    private let ring = CAShapeLayer(), thread = CAShapeLayer()
    private let ghosts = (0..<4).map{_ in CAShapeLayer()}
    private let cloud = CAShapeLayer()
    private let badge = UILabel(), symbol = UILabel()
    override init(frame:CGRect) {
        super.init(frame:frame)
        cloud.fillColor = UIColor.systemMint.withAlphaComponent(0.20).cgColor
        layer.addSublayer(cloud)
        for shape in ghosts {
            shape.lineWidth = 1.7
            shape.lineDashPattern = [3,3]
            shape.fillColor = UIColor.white.withAlphaComponent(0.28).cgColor
            shape.strokeColor = UIColor(red:0.05,green:0.45,blue:0.62,alpha:0.8).cgColor
            layer.addSublayer(shape)
        }
        for shape in [ring,thread] {
            shape.fillColor = UIColor.clear.cgColor
            shape.lineWidth = 3
            shape.lineCap = .round
            shape.shadowColor = UIColor.white.cgColor
            shape.shadowOpacity = 0.8
            shape.shadowRadius = 2
            shape.shadowOffset = .zero
            layer.addSublayer(shape)
        }
        thread.lineDashPattern = [4,6]
        for label in [badge,symbol] {
            label.font = .systemFont(ofSize:13,weight:.bold)
            label.textAlignment = .center
            label.textColor = .white
            label.clipsToBounds = true
            addSubview(label)
        }
        symbol.layer.cornerRadius = 11
        badge.layer.cornerRadius = 15
    }
    required init?(coder:NSCoder) { fatalError("Programmatic view") }
    func show(from a:CGPoint?,radius:CGFloat,to b:CGPoint,element:String,label:String,color:UIColor,bond:Bool,slots:[CGPoint],active:Int?,strength:CGFloat) {
        isHidden = false
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        ring.path = nil
        thread.path = nil
        cloud.path = nil
        for (k,shape) in ghosts.enumerated() {
            shape.isHidden = !slots.indices.contains(k) || k == active
            if !shape.isHidden {
                let p = slots[k]
                shape.path = UIBezierPath(ovalIn:CGRect(x:p.x-10,y:p.y-10,width:20,height:20)).cgPath
            }
        }
        if let a {
            let r = radius+6
            ring.strokeColor = color.cgColor
            ring.path = UIBezierPath(ovalIn:CGRect(x:a.x-r,y:a.y-r,width:2*r,height:2*r)).cgPath
            if bond {
                let angle = atan2(b.y-a.y,b.x-a.x)
                let width = hypot(b.y-a.y,b.x-a.x)
                let h = 4 + 5*strength
                let haze = UIBezierPath(ovalIn:CGRect(x:-width/2,y:-h,width:width,height:2*h))
                haze.apply(CGAffineTransform(translationX:(a.x+b.x)/2,y:(a.y+b.y)/2).rotated(by:angle))
                cloud.path = haze.cgPath
                let path = UIBezierPath()
                path.move(to:a)
                path.addLine(to:b)
                thread.path = path.cgPath
                thread.strokeColor = UIColor.systemMint.cgColor
            }
        }
        symbol.backgroundColor = UIColor.black.withAlphaComponent(0.67)
        symbol.text = element
        symbol.frame = CGRect(x:b.x+7,y:b.y-24,width:26,height:22)
        badge.backgroundColor = color
        badge.isHidden = label.isEmpty
        badge.text = label
        let w = min(bounds.width-12,badge.intrinsicContentSize.width+26)
        let top = min(b.y,a?.y ?? b.y)-max(58,radius+40)
        badge.frame = CGRect(x:max(6,min(bounds.width-w-6,b.x-w/2)),y:max(5,top),width:w,height:30)
    }
}

// MARK: - Coupled pulling and release
extension LabScene {
    func cancelPull() {
        guard motion != nil || pulling != nil else { return }
        gestureStart = nil
        holdAtom = nil
        pulling = nil
        lab?.tension = nil
        settle()
    }
    private func finishPull(_ physics:PullDynamics) {
        guard let lab else { return }
        lab.senses.rest()
        if let changed = physics.release() {
            lab.update(changed)
            lab.senses.play(.rupture(energy:physics.energy ?? 350))
            lab.learned(1)
            var text = "Ring opened · One connected model"
            if changed.parts.count != physics.source.parts.count {
                // Name what was made, not only what was done.
                func name(_ i:Int) -> String {
                    let ids = changed.fragment(i)
                    return changed.groupName(ids) ?? (ids.count == 1 ? changed.label(ids,lab.catalog) : changed.formula(ids))
                }
                text = name(physics.edge.a) + "  +  " + name(physics.edge.b)
                switch physics.electronPath {
                case .share: text += "\n" + (physics.energy.map { "Costs ≈ \($0) kJ/mol  ·  " } ?? "") + "One electron each"
                case .fixed,.moving: text += "\nOne side keeps both electrons"
                case nil: break
                }
            }
            lab.say(text,seconds:2.8)
        } else { lab.senses.play(.rebound(Double(physics.progress))) }
        live = nil
        motion = physics
        motionTime = CACurrentMediaTime()
        pose(physics)
    }
    private func pose(_ m:PullDynamics) {
        guard let lab,let overlay = stressView else { return }
        let reduce = UIAccessibility.isReduceMotionEnabled
        let points = reduce && m.phase != .dragging ? m.target : m.visible()
        for c in clusters {
            c.node.position = .zero
            c.node.scale = .one
        }
        for id in m.ids {
            guard let v = points[id],let site = lab.bench.sites[id] else { continue }
            let p = v*unit
            balls[id]?.position = p
            displayed[id] = p
            if let shade = shadesByID[id] {
                let radius = unit*site.atom.radius
                let gap = max(0,p.y-radius)
                let index = min(6,Int(gap/(0.6*radius)))
                let spread = 3.9*radius + 0.56*gap
                shade.position = [p.x,0.00045,p.z]
                shade.scale = [spread,1,spread]
                shade.isEnabled = index < 6
                if shade.name != String(index), index < shadowMaterials.count {
                    shade.name = String(index)
                    shade.model?.materials = [shadowMaterials[index]]
                }
            }
        }
        for (i,node,offset) in orbit {
            if let v = displayed[i] { node.position = v+offset }
        }
        for mark in resonanceMarks { mark.isEnabled = false }
        contactMarks?.isEnabled = false
        var n = 0
        if lab.layers.hydrogen {
            for c in m.contacts where c.attraction != nil {
                guard let a = displayed[c.i], let b = displayed[c.j],simd_distance(a,b) < unit*2.65 else { continue }
                for k in 3...8 {
                    if weakDots.count <= n {
                        weakDots.append(sphere(in:rig,.zero,radius:0.00155,color:.systemTeal,text:"",glow:true,hit:false))
                    }
                    weakDots[n].isEnabled = true
                    weakDots[n].position = a+(b-a)*Float(k)/11
                    n += 1
                }
            }
        }
        for dot in weakDots.dropFirst(n) { dot.isEnabled = false }
        for (bond,rods) in movingLinks {
            guard let a = displayed[bond.a],let b = displayed[bond.b],let x = m.target[bond.a],let y = m.target[bond.b] else { continue }
            let length = max(0.00001,simd_distance(a,b))
            let axis = length > 0.00002 ? (b-a)/length : V3(0,1,0)
            let side = simd_normalize(simd_cross(axis,abs(axis.z) < 0.91 ? V3(0,0,1) : V3(0,1,0)))
            let chosen = bond.has(m.edge.a) && bond.has(m.edge.b)
            var strain = min(1,abs(length/unit - simd_distance(x,y))*(chosen ? 0.7 : 3.8))
            if chosen && m.phase == .dragging { strain = max(strain,m.progress) }
            let width = unit * (rods.count > 1 ? 0.069 : 0.11) * (1 - (chosen ? 0.66 : 0.22)*strain)
            let band = lab.layers.stress && strain > 0.045 ? min(3,Int(strain*4)) : -1
            for (k,rod) in rods.enumerated() {
                rod.position = (a+b)*0.5 + (Float(k)-Float(rods.count-1)*0.5)*3.2*width*side
                rod.scale = [width,length,width]
                rod.orientation = simd_quatf(from:[0,1,0],to:axis)
                if rod.name != String(band) {
                    rod.name = String(band)
                    if band < 0 { rod.model?.materials = [cold] }
                    else { rod.model?.materials = [warm[band]] }
                }
            }
        }
        guard let a = screen(m.edge.a),let b = screen(m.edge.b) else { overlay.isHidden = true; return }
        overlay.a = a
        overlay.b = b
        overlay.progress = CGFloat(m.progress)
        overlay.phase = m.phase
        overlay.age = CGFloat(m.age)
        overlay.time = CGFloat(m.time)
        overlay.electrons = m.electronPath
        overlay.stress = lab.layers.stress
        overlay.reduced = reduce
        overlay.motion.removeAll(keepingCapacity:true)
        if lab.layers.stress && !reduce {
            for i in m.ids where i != m.edge.a && i != m.edge.b {
                let strain = simd_distance(m.pos[i]!,m.target[i]!)
                let strength = min(1,strain*2.8 + simd_length(m.velocity[i]!)*0.055)
                if strength > 0.065,let p = screen(i) { overlay.motion.append((p,CGFloat(strength))) }
            }
        }
        overlay.isHidden = false
        overlay.setNeedsDisplay()
    }
}

@MainActor
private final class StressView:UIView {
    var a = CGPoint.zero,b = CGPoint.zero
    var progress:CGFloat = 0,age:CGFloat = 0,time:CGFloat = 0
    var phase:PullDynamics.Phase = .dragging
    var electrons:ElectronPath?
    var stress = true,reduced = false
    var motion = [(CGPoint,CGFloat)]()
    override func draw(_ rect:CGRect) {
        guard let c = UIGraphicsGetCurrentContext() else { return }
        let mid = CGPoint(x:(a.x+b.x)/2,y:(a.y+b.y)/2)
        let theta = atan2(b.y-a.y,b.x-a.x)
        let separation = hypot(b.x-a.x,b.y-a.y)
        let cyan = UIColor(red:0.08,green:0.94,blue:1,alpha:1)
        let gold = UIColor(red:1,green:0.63,blue:0.13,alpha:1)
        func disc(_ p:CGPoint,_ r:CGFloat,_ color:UIColor,_ filled:Bool = false) {
            let box = CGRect(x:p.x-r,y:p.y-r,width:r*2,height:r*2)
            if filled { c.setFillColor(color.cgColor); c.fillEllipse(in:box) }
            else { c.setStrokeColor(color.cgColor); c.strokeEllipse(in:box) }
        }
        c.setLineWidth(2.3)
        for (pt,strength) in motion {
            disc(pt,15+14*strength,cyan.withAlphaComponent(0.78*strength))
        }
        if phase == .dragging {
            c.saveGState()
            c.translateBy(x:mid.x,y:mid.y)
            c.rotate(by:theta)
            let hue = progress > 0.76 ? gold : cyan
            if stress {
                let w = max(10,separation*0.47),h = 8+progress*6
                c.setShadow(offset:.zero,blur:11,color:hue.cgColor)
                let box = CGRect(x:-w,y:-h,width:2*w,height:2*h)
                c.setFillColor(hue.withAlphaComponent(0.17).cgColor)
                c.fillEllipse(in:box)
                c.setStrokeColor(hue.withAlphaComponent(0.84).cgColor)
                c.strokeEllipse(in:box)
                if !reduced {
                    for i in 0..<3 {
                        let t = (time*1.25+CGFloat(i)/3).truncatingRemainder(dividingBy:1)
                        let r = (1-t)*(28+progress*48)+5
                        disc(.zero,r,hue.withAlphaComponent(t*0.84*progress))
                    }
                }
            }
            if electrons != nil {
                for side:CGFloat in [-1,1] {
                    disc(CGPoint(x:side*6,y:side*4),4,.white,true)
                    disc(CGPoint(x:side*6,y:side*4),2.3,.systemIndigo,true)
                }
            }
            c.restoreGState()
        } else if phase == .broken,let path = electrons {
            let u = reduced ? 1 : min(1,age/0.48)
            let t = u*u*(3-2*u)
            c.setAlpha(min(1,max(0,(1.62-age)*3.2)))
            for (k,pt) in [a,b].enumerated() {
                let count = path == .share ? 1 : ((path == .fixed) == (k == 0) ? 2 : 0)
                let anchor = CGPoint(x:pt.x,y:pt.y-31)
                disc(anchor,14,UIColor(red:0.06,green:0.10,blue:0.23,alpha:0.94),true)
                if count != 1 {
                    let sign = count == 0 ? "+" : "−"
                    let attributes:[NSAttributedString.Key:Any] = [.font:UIFont.boldSystemFont(ofSize:19),.foregroundColor:count == 0 ? gold : cyan]
                    (sign as NSString).draw(at:CGPoint(x:anchor.x-6,y:anchor.y-12),withAttributes:attributes)
                }
                for i in 0..<count {
                    let x = anchor.x+(CGFloat(i)-CGFloat(count-1)*0.5)*10
                    let y = anchor.y+(count == 2 ? -16 : 0)
                    let p = CGPoint(x:mid.x+(x-mid.x)*t,y:mid.y+(y-mid.y)*t)
                    disc(p,5,.systemIndigo,true)
                    disc(p,3.5,.white,true)
                }
            }
        }
    }
}

// MARK: - Interactive assembly
// The preview owns positions only. The committed graph stays immutable until
// release, so sliding away from a target never costs an undo step.
private final class Approach {
    let base:[Int:V3]
    let parts:[[Int]]
    let radii:[Int:Float]
    let free:[Int:Int]
    var current:[Int:V3]
    var springs = [Int:Drift]()
    var cursor = Drift()
    var started = false
    var age:Float = 0
    var last:Double = 0
    var axes = [V3]()
    var slot:Int?
    var candidate = [Int:V3]()
    var levels = [Int:Int]()
    var distance:Float = 1
    var bounce = V3.zero
    var lastAway = V3(0,1,0)
    var shellRadius:Float
    var scale:Float = 1.17
    init(_ g:Bench,ar:Bool,element:String,initial:[Int:V3]) {
        base = PullDynamics.world(g,ar:ar)
        current = initial
        parts = ar ? g.parts : []
        radii = g.sites.mapValues{$0.atom.radius}
        free = Dictionary(uniqueKeysWithValues:g.sites.keys.map{($0,g.free($0))})
        shellRadius = Site(element:element,p:.zero).atom.radius
        for (i,p) in base { springs[i] = Drift(value:initial[i] ?? p) }
    }
}

extension LabScene {
    private func projectModel(_ p:V3) -> CGPoint? {
        guard let q = view?.project(rig.convert(position:p*unit,to:nil)),
              q.x.isFinite,q.y.isFinite else { return nil }
        return q
    }
    private func currentPose() -> [Int:V3] {
        var result = [Int:V3]()
        for (i,ball) in balls { result[i] = ball.position(relativeTo:rig)/unit }
        return result
    }
    private func align(_ rods:[ModelEntity],_ a:V3,_ b:V3) {
        let length = simd_length(b-a)
        guard length > 0.00001 else { return }
        let axis = (b-a)/length
        let side = simd_normalize(simd_cross(axis,abs(axis.z)<0.91 ? V3(0,0,1) : V3(0,1,0)))
        let r:Float = unit * (rods.count == 1 ? 0.11 : 0.069)
        for (k,rod) in rods.enumerated() {
            rod.position = (a+b)*0.5 + side*((Float(k)-Float(rods.count-1)*0.5)*3.2*r)
            rod.scale = [r,length,r]
            rod.orientation = simd_quatf(from:[0,1,0],to:axis)
        }
    }
    // Keep parent transforms intact. All transient coordinates are in the
    // rig's local frame, which is also the frame of the table contact shadows.
    private func applyAssembly(_ points:[Int:V3],final:Bool = false) {
        guard let lab else { return }
        var local = [Int:V3](minimumCapacity:points.count)
        for (i,p) in points {
            guard let node = nodes[i],let ball = balls[i] else { continue }
            let v = (p*unit-node.position)/node.scale
            local[i] = v
            ball.position = v
            if let sh = shadesByID[i],let site = (reactionTable?.before.sites[i] ?? lab.bench.sites[i]) {
                let gap = max(0,p.y-site.atom.radius)
                let bucket = min(6,Int(gap/(0.6*site.atom.radius)))
                let projected = rig.orientation.act(p*unit)
                sh.position = [projected.x,0.00045,projected.z]
                sh.isEnabled = bucket < 6 && looseID != i
                let size = (3.9*site.atom.radius+0.56*gap)*unit
                sh.scale = [size,1,size]
                if sh.name != String(bucket),bucket < shadowMaterials.count {
                    sh.name = String(bucket)
                    sh.model?.materials = [shadowMaterials[bucket]]
                }
            }
        }
        for (i,item,offset) in orbit {
            if let p = local[i] { item.position = p+offset }
        }
        for (link,rods) in movingLinks {
            if let a = local[link.a],let b = local[link.b] { align(rods,a,b) }
        }
        for mark in resonanceMarks { mark.isEnabled = final }
        contactMarks?.isEnabled = final
    }
    private func impact(_ bond:Bond) {
        guard let lab,let a = balls[bond.a],let b = balls[bond.b],let flare = effects else { return }
        let energy = impactEnergy ?? bond.reference(lab.bench) ?? 350
        if energy < 0 { lab.senses.play(.place); return }
        if let node = nodes[bond.a] {
            activeCluster = node
            flashOrigin = (a.position+b.position)*0.5
            flashStarted = CACurrentMediaTime()
            flare.start(profile:BurstProfile(energy))
        }
        lab.senses.play(.bond(order:bond.order,energy:energy))
    }
    private func stepAssembly(_ now:Double) {
        if let spent {
            let t = Float(now-spentAt)
            if t > 0.28 {
                spent.removeFromParent()
                self.spent = nil
            } else {
                spent.position = spentStart + spentVelocity * (1-exp(-12*t))
                spent.scale = V3(repeating:1.12*(1-Docking.ease(t/0.28)))
            }
        }
        guard let animation = arrival else { return }
        let t = Float(now-arrivedAt)
        let done = t >= animation.duration
        applyAssembly(animation.frame(t),final:done)
        guard done else { return }
        arrival = nil
        // Contact. The live body carries the shock through the other bonds.
        let bonds = fresh
        fresh.removeAll()
        startLive(animation.end)
        if let b = impactBond {
            impactBond = nil
            let share = 1/Float(max(1,bonds.count)).squareRoot()
            for x in bonds {
                let strength = min(1,Float(x.reference(lab?.bench ?? Bench()) ?? 350)/750)
                live?.kick(x.a,x.b,strength:strength*share)
            }
            impact(b)
        }
    }
    // Preserve the preview pose and reuse the existing sphere, shadow and
    // cylinder entities when the graph acquires a new edge.
    func commitAssembly(_ bond:Bond,energy:Int?,fresh bonds:[Bond]) {
        impactEnergy = energy
        guard let lab,lab.editing,anchor != nil else { render(); return }
        let graph = lab.bench
        var from = currentPose()
        recycledAtoms = balls
        recycledShadows = shadesByID
        for (edge,rods) in movingLinks { recycledRods[[edge.a,edge.b]] = rods }
        let end = PullDynamics.world(graph,ar:lab.isAR)
        if let held,held.isEnabled {
            from[bond.b] = held.position/unit
            recycledAtoms[bond.b] = held
        }
        // Tile taps and Fill H also get a short approach from the open side.
        for (id,p) in end where from[id] == nil {
            let base = graph.neighbors(id).first.flatMap{end[$0]} ?? p
            from[id] = p + (p-base)*0.37
        }
        let animation = BondArrival(graph:graph,from:from,bond:bond,ar:lab.isAR)
        render()
        recycledAtoms.removeAll()
        recycledRods.removeAll()
        recycledShadows.removeAll()
        if UIAccessibility.isReduceMotionEnabled { impact(bond); return }
        arrivedAt = CACurrentMediaTime()
        arrival = animation
        impactBond = bond
        fresh = bonds
        applyAssembly(animation.start)
    }
    func cancelAtom(reject:Bool = false) {
        guard let lab,let flight = gestureFlight else { clearHold(); return }
        var from = currentPose()
        if let held,let i = looseID,held.isEnabled {
            from[i] = held.position/unit
        } else if reject,let held, !UIAccessibility.isReduceMotionEnabled {
            spent?.removeFromParent()
            spent = held
            spentAt = CACurrentMediaTime()
            spentStart = held.position
            spentVelocity = flight.lastAway * (0.78*unit)
            self.held = nil
        }
        clearHold()
        if UIAccessibility.isReduceMotionEnabled { applyAssembly(flight.base,final:true); return }
        arrival = BondArrival(graph:lab.bench,from:from,bond:nil,ar:lab.isAR)
        arrivedAt = CACurrentMediaTime()
        impactBond = nil
        applyAssembly(from)
    }
    func previewAtom(_ e:String,at p:CGPoint,existing:Int? = nil) {
        guard let lab,let view,lab.editing,lab.active,lab.tool.places,anchor != nil,
              view.bounds.contains(p) else { cancelAtom(); return }
        guard existing != nil || lab.canTake(e) else { cancelAtom(); return }
        if heldName != e || looseID != existing || lab.order != heldOrder {
            takeOver()
            clearHold()
            let g = lab.bench
            let flight = Approach(g,ar:lab.isAR,element:e,initial:currentPose())
            gestureFlight = flight
            live = nil
            heldName = e
            heldOrder = lab.order
            looseID = existing
            hideLoose(true)
            effects?.isHidden = true
            lab.notice = ""
            let extras:[String:UIColor] = ["Cl":.systemGreen,"F":.systemMint,"S":.systemYellow,"Br":.brown,"I":.purple]
            held = sphere(in:rig,.zero,radius:unit*flight.shellRadius,color:colors[e] ?? extras[e] ?? .gray,text:"floating",hit:false)
            if let i = existing,let old = flight.current[i] {
                flight.cursor.value = old
                flight.started = true
                flight.scale = 1
            }
            lab.senses.play(.pickup)
        }
        heldPoint = p
        // Update once per display frame, even when UIKit sends more samples.
        if gestureFlight?.last == 0 { aim(e,at:p,existing:existing,now:CACurrentMediaTime()) }
    }
}

extension LabScene {
    private func aim(_ e:String,at p:CGPoint,existing:Int?,now:Double) {
        guard let lab,let view,let held,let f = gestureFlight else { return }
        let dt:Float = f.last == 0 ? 1/60 : min(0.05,max(0,Float(now-f.last)))
        f.last = now
        let reduce = UIAccessibility.isReduceMotionEnabled
        let g = lab.bench
        let full = existing == nil && g.sites.count >= Bench.limit
        let pointer = CGPoint(x:p.x,y:max(6,p.y-24))
        let free = plane(pointer,height:f.shellRadius)
        freePosition = free.flatMap{simd_length($0) < 40 ? $0 : nil}
        let raw:V3? = freePosition.map{lab.isAR ? V3($0.x,f.shellRadius,-$0.y) : $0}
        var options = [SnapSite]()
        for (i,base) in f.base where i != existing {
            guard let q = projectModel(base),view.bounds.contains(q) else { continue }
            let d = hypot(q.x-pointer.x,q.y-pointer.y)
            if d < 175 {
                let radius = pixelRadius(i)
                // An intentional touch directly over the atom also counts.
                let finger = hypot(q.x-p.x,q.y-p.y)
                let gap = finger < min(14,radius*0.8) && d > radius ? min(d,finger+9) : d
                options.append(SnapSite(id:i,distance:Double(gap),radius:Double(radius),available:f.free[i] ?? 0))
            }
        }
        let match = Magnet.resolve(options,element:e,order:heldOrder,locked:lock)
        let candidate = full ? nil : match.target
        let changed = lock != candidate
        if changed {
            // Catch and let go smoothly instead of lunging.
            f.age = min(f.age,0.02)
            lock = candidate
            staged = nil
            f.slot = nil
            f.candidate = [:]
            f.levels = [:]
            if let i = lock,let s = g.sites[i] {
                f.axes = g.landingAxes(at:i,element:e,order:heldOrder)
                f.distance = Bench.length(s.element,e,heldOrder)
                f.levels = g.distances(from:i)
            }
        }
        let previousBlock = lockedOut
        lockedOut = match.blocked
        var label = ""
        var tint = UIColor(red:0.045,green:0.39,blue:0.33,alpha:1)
        var aim = raw
        var slots = [CGPoint]()
        var lean = V3.zero
        var strength:Float = 0
        if let i = lock,let origin = f.base[i] {
            let center = projectModel(origin) ?? pointer
            let centered = hypot(pointer.x-center.x,pointer.y-center.y) < 11
            var costs = [Float]()
            for axis in f.axes {
                let tip = origin+axis*f.distance
                let q = projectModel(tip) ?? center
                slots.append(q)
                let cover = max(0,20-hypot(q.x-center.x,q.y-center.y))
                var cost = Float(hypot(q.x-pointer.x,q.y-pointer.y)+cover)
                for (j,x) in f.base where j != i && j != existing {
                    if simd_distance(x,tip) < (f.radii[j] ?? 0.45)+f.shellRadius { cost += 55 }
                }
                costs.append(cost)
            }
            let chosen = Docking.slot(costs,previous:f.slot,centered:centered)
            if chosen != f.slot,let k = chosen {
                f.slot = k
                staged = g.staging(e,at:i,order:heldOrder,ar:lab.isAR,loose:existing,axis:f.axes[k])
                if let staged { f.candidate = PullDynamics.world(staged,ar:lab.isAR) }
                if now-hintTime > 0.075 {
                    lab.senses.play(.site)
                    hintTime = now
                }
            }
            if let graph = staged,let b = graph.edges.last,let rest = f.candidate[b.b] {
                let incoming = raw ?? rest
                let toward = incoming-origin
                let axis = simd_length(toward) > 0.08 ? simd_normalize(toward) : f.axes[chosen ?? 0]
                let energy = min(1,Float(b.reference(graph) ?? 350)/800)
                let proximity = Float(match.strength)
                let cost = chosen.map{costs[$0]} ?? 100
                let vicinity = Docking.ease(1-cost/48)
                strength = min(1,max(proximity,vicinity) * (0.98+0.07*energy))
                let approach = min(1,strength*1.06)
                let final = rest + (rest-(f.candidate[i] ?? origin))*0.105
                aim = incoming + (final-incoming)*approach
                lean = (axis*0.12 + f.axes[chosen ?? 0]*0.09)*strength
                if lab.isAR { lean.y = 0 }
                label = "Release  ·  "+g.sites[i]!.element+b.symbol+e
                lab.senses.sustain(.magnet,level:Double(strength*(0.55+0.45*energy)),pitch:Double(strength))
            }
        } else if let blocked = match.blocked,let s = g.sites[blocked],let center = f.base[blocked] {
            if previousBlock != blocked { f.levels = g.distances(from:blocked) }
            let direction = (raw ?? center)-center
            var away = direction
            if lab.isAR { away.y = 0 }
            if simd_length(away)>0.15 { f.lastAway = simd_normalize(away) }
            let shell = (f.radii[blocked] ?? 0.45)+f.shellRadius+0.37
            var repel = Docking.push(away,clearance:shell,fallback:f.lastAway)
            if lab.isAR { repel.y = 0 }
            aim = (raw ?? center)+repel
            // The full atom gives way a little as it pushes back.
            lean = -f.lastAway*(0.17*min(1,simd_length(repel)/shell))
            if previousBlock != blocked && now-hintTime > 0.12 {
                lab.senses.play(.reject)
                hintTime = now
            }
            label = g.free(blocked) == 0 ? "\(s.element) is full" : "Needs fewer bonds"
            tint = .systemOrange
        }
        if lock == nil || strength < 0.03 { lab.senses.rest() }
        if full { label = "64 atom limit"; tint = .systemOrange }
        if aim == nil { label = "Aim at the table" }
        if let aim {
            if !f.started || reduce { f.cursor = Drift(value:aim); f.started = true }
            else {
                // Ease into the hand on pickup, then track the finger closely.
                f.age += dt
                f.cursor.follow(aim,dt:dt,frequency:lock == nil && lockedOut == nil ? min(108,24+f.age*620) : min(49,15+f.age*190))
            }
            if lab.isAR { f.cursor.value.y = max(f.cursor.value.y,f.shellRadius) }
            held.position = f.cursor.value*unit
            let desired:Float = reduce ? 1 : 1.12 - 0.12*strength
            f.scale += (desired-f.scale)*(1-exp(-29*dt))
            held.scale = V3(repeating:f.scale)
        }
        held.isEnabled = aim != nil
        for (i,base) in f.base {
            var goal = base
            if let depth = f.levels[i],let relaxed = f.candidate[i],let anchor = lock,let pivot = f.base[anchor] {
                let weight = 1/(1+0.43*Float(depth))
                let arm = base-pivot
                let turn = simd_cross(simd_cross(arm,lean),arm) * (0.095*weight)
                goal += (relaxed-base)*(strength*0.84) + lean*weight + turn
            } else if lockedOut != nil,let depth = f.levels[i] {
                goal += lean/(1+0.43*Float(depth))
            }
            if reduce { f.current[i] = goal }
            else {
                f.springs[i]?.follow(goal,dt:dt,frequency:34)
                f.current[i] = f.springs[i]?.value ?? base
            }
        }
        BondArrival.ground(&f.current,groups:f.parts,radii:f.radii)
        applyAssembly(f.current)
        let id = lock ?? lockedOut
        let start = id.flatMap{f.current[$0]}.flatMap{projectModel($0)}
        magnetView?.show(from:start,radius:id.map{pixelRadius($0)} ?? 0,
                         to:projectModel(f.cursor.value) ?? pointer,element:e,label:label,color:tint,
                         bond:staged != nil,slots:slots,active:f.slot,strength:CGFloat(strength))
    }

    func releaseAtom(_ e:String,at p:CGPoint,existing:Int? = nil) {
        guard let lab,let view,view.bounds.contains(p),lab.active,
              lab.editing,lab.tool.places else { cancelAtom(); return }
        guard existing != nil || lab.canTake(e) else { cancelAtom(); return }
        previewAtom(e,at:p,existing:existing)
        aim(e,at:p,existing:existing,now:CACurrentMediaTime())
        lab.showElements = false
        if let proposed = staged {
            lab.update(proposed,flash:proposed.edges.last)
            lab.learned(existing == nil ? 0 : 2)
            return
        }
        if lockedOut != nil || (lab.bench.sites.count >= Bench.limit && existing == nil) {
            cancelAtom(reject:true)
            return
        }
        guard let spot = freePosition else { cancelAtom(); lab.say("Aim at the table."); return }
        var g = lab.bench
        if let i = existing,let s = g.sites[i] {
            g.selected = i
            guard g.move([i],by:spot-s.p,avoid:lab.layers.steric) else {
                cancelAtom(reject:true)
                return
            }
        } else {
            guard g.insert(e,at:spot) != nil else { cancelAtom(); return }
        }
        var from = currentPose()
        if let i = g.selected,let held { from[i] = held.position/unit }
        lab.update(g)
        lab.senses.play(.place)
        if !UIAccessibility.isReduceMotionEnabled {
            startLive(from)
            if let live { applyAssembly(grounded(live.positions)) }
        }
    }
}

extension LabScene {
    /// Mark a solved structure once the last bond has landed. The frame loop
    /// keeps the time, so leaving the puzzle or undoing cancels it.
    func celebrate(full:Bool,after delay:Double = 0.62) {
        guard let lab else { return }
        party = (CACurrentMediaTime()+delay,full,lab.place)
    }
    private func stepParty(_ now:Double) {
        guard let due = party,now >= due.time else { return }
        party = nil
        guard let lab,lab.place == due.round,lab.solvedNow,
              let first = displayed.keys.min(),let node = nodes[first] else { return }
        live?.bloom(due.full ? 1 : 0.5)
        activeCluster = node
        flashOrigin = displayed.values.reduce(V3.zero,+)/Float(displayed.count)
        flashStarted = now
        effects?.start(profile:BurstProfile(due.full ? 745 : 467))
        lab.senses.play(due.full ? .win : .latch)
    }
    func fit(_ graph: Bench, within reach: Float = 5) {
        let radius = graph.sites.values.map { simd_length($0.p)+$0.atom.radius }.max() ?? 1
        zoom = min(1,reach/max(1,radius))
        transform()
    }

    func collide(_ trial: Trial) {
        guard let lab, anchor != nil else { lab?.phase = .question; return }
        let animation = Collision(trial,ar:lab.isAR)
        collisionStart = CACurrentMediaTime()
        collision = animation
    }

    private func animateCollision(_ motion: Collision, _ now: Double) {
        guard let lab, lab.experimenting, lab.phase == .tracing else { collision = nil; return }
        let reduced = UIAccessibility.isReduceMotionEnabled
        let progress = reduced ? 1 : Float((now-collisionStart)/(motion.blocked == nil ? 1.65 : 0.85))
        if progress < 1 {
            applyAssembly(motion.frame(progress))
            if motion.blocked == nil && progress > 0.4 {
                for (bond,rods) in movingLinks where motion.table.participants.contains(bond.a) {
                    for rod in rods { rod.isEnabled = false }
                }
            }
            return
        }
        collision = nil
        lab.phase = motion.blocked == nil ? .products : .question
        render()
        if let text = motion.blocked {
            lab.senses.play(.rebound(0.5))
            lab.say(text,seconds:3)
        } else {
            lab.senses.play(.tick)
            if let i = lab.tracked, let from = motion.table.sources[i], let to = motion.table.destinations[i] {
                lab.say(motion.table.before.sites[i]!.atom.title + " · " + from + " → " + to)
            }
        }
    }
}

import AVFoundation
import CoreHaptics
import UIKit

// MARK: - Touch and sound
// Haptics and audio have separate switches. Every sound is generated on the
// device by Tone. The ambient audio category respects the silent switch and
// mixes with music that is already playing.
@MainActor
final class Senses {
    enum Cue {
        case pickup, latch, site, place, reject, tick, win
        case bond(order:Int,energy:Int)
        case rupture(energy:Int)
        case rebound(Double)
    }
    enum Sustain { case magnet, stretch }

    var haptics:Bool {
        didSet { UserDefaults.standard.set(haptics,forKey:"haptics"); if !haptics { stopBuzz() } }
    }
    var sound:Bool {
        didSet { UserDefaults.standard.set(sound,forKey:"sound"); if !sound { hum.set(level:0,pitch:hum.pitch); audio?.pause() } }
    }
    private var engine:CHHapticEngine?
    private var buzz:CHHapticAdvancedPatternPlayer?
    private var audio:AVAudioEngine?
    private var voices = [AVAudioPlayerNode]()
    private var buffers = [Tone:AVAudioPCMBuffer]()
    private var voice = 0
    private let hum = Hum()

    init() {
        let store = UserDefaults.standard
        store.register(defaults:["haptics":true,"sound":true])
        haptics = store.bool(forKey:"haptics")
        sound = store.bool(forKey:"sound")
    }

    /// Build the sounds and wake the haptic engine before the first touch.
    func warm() {
        if sound { openSession() }
        if haptics { _ = startHaptics() }
    }

    func play(_ cue:Cue) {
        switch cue {
        case .pickup:
            tap([(0,0.42,0.55)])
            emit(.pickup,0.5)
        case .latch: tap([(0,0.62,0.35)])
        case .site: tap([(0,0.34,0.72)])
        case .tick: tap([(0,0.28,0.5)])
        case .win:
            tap([(0,0.5,0.5),(0.10,0.7,0.5),(0.20,1,0.45)],tail:(0.32,0.4))
            emit(.win,0.8)
        case .place:
            tap([(0,0.35,0.3)])
            emit(.place,0.5)
        case .reject:
            tap([(0,0.42,0.62),(0.11,0.28,0.50)])
            emit(.reject,0.7)
        case .bond(let order,let energy):
            let gain = Float(min(1,max(0,Double(energy)/850)))
            switch order {
            case 3...: tap([(0,Feel.form(3,energy),0.22),(0.055,0.6,0.15)],tail:(0.36,0.55))
            case 2: tap([(0,Feel.form(2,energy),0.36)],tail:(0.20,0.46))
            default: tap([(0,Feel.form(1,energy),0.46)],tail:(0.12,0.36))
            }
            emit(.bond(order),0.65+0.35*gain)
        case .rupture(let energy):
            // The bond lets go, then the feeling drains out of the hand.
            tap([(0,Feel.rupture(energy),0.8)],tail:(0.42,0.26))
            emit(.rupture,0.6)
        case .rebound(let level):
            tap([(0,Float(0.2+0.4*min(1,max(0,level))),0.15)])
        }
    }

    /// A continuous buzz and tone that follow a level from 0 to 1.
    func sustain(_ kind:Sustain,level:Double,pitch:Double) {
        let x = Float(min(1,max(0,level))), p = Float(min(1,max(0,pitch)))
        if sound,startAudio() {
            let base:Float = kind == .magnet ? 92 : 74
            hum.set(level:(kind == .magnet ? 0.085 : 0.12)*x,pitch:base*(1+(kind == .magnet ? 0.75 : 1.5)*p))
        }
        guard haptics,let engine = startHaptics() else { return }
        if buzz == nil {
            guard x > 0.03 else { return }
            let event = CHHapticEvent(eventType:.hapticContinuous,parameters:[
                CHHapticEventParameter(parameterID:.hapticIntensity,value:1),
                CHHapticEventParameter(parameterID:.hapticSharpness,value:0.3)],relativeTime:0,duration:20)
            guard let pattern = try? CHHapticPattern(events:[event],parameters:[
                    CHHapticDynamicParameter(parameterID:.hapticIntensityControl,value:0,relativeTime:0)]),
                  let player = try? engine.makeAdvancedPlayer(with:pattern) else { return }
            player.loopEnabled = true
            do { try player.start(atTime:CHHapticTimeImmediate) } catch { return }
            buzz = player
        }
        let strength = (kind == .magnet ? 0.46 : 0.82)*x
        let sharpness = kind == .magnet ? -0.1+0.3*p : -0.2+0.6*p
        do {
            try buzz?.sendParameters([
                CHHapticDynamicParameter(parameterID:.hapticIntensityControl,value:strength,relativeTime:0),
                CHHapticDynamicParameter(parameterID:.hapticSharpnessControl,value:sharpness,relativeTime:0)],atTime:CHHapticTimeImmediate)
        } catch { buzz = nil }
    }
    func rest() {
        hum.set(level:0,pitch:hum.pitch)
        stopBuzz()
    }
    private func stopBuzz() {
        try? buzz?.stop(atTime:CHHapticTimeImmediate)
        buzz = nil
    }

    // MARK: Haptics
    private func startHaptics() -> CHHapticEngine? {
        guard CHHapticEngine.capabilitiesForHardware().supportsHaptics else { return nil }
        if engine == nil {
            guard let made = try? CHHapticEngine() else { return nil }
            made.playsHapticsOnly = true
            made.isAutoShutdownEnabled = true
            made.stoppedHandler = Self.onMain(self) { $0.buzz = nil; $0.running = false }
            made.resetHandler = Self.onReset(self) { $0.buzz = nil; $0.running = false }
            engine = made
        }
        if !running {
            do { try engine?.start(); running = true } catch { return nil }
        }
        return engine
    }
    private var running = false
    // The engine calls back on its own queue. Build these outside the main actor.
    nonisolated private static func onMain(_ owner:Senses,_ work:@escaping @MainActor (Senses)->Void) -> CHHapticEngine.StoppedHandler {
        { [weak owner] _ in Task { @MainActor [weak owner] in if let owner { work(owner) } } }
    }
    nonisolated private static func onReset(_ owner:Senses,_ work:@escaping @MainActor (Senses)->Void) -> CHHapticEngine.ResetHandler {
        { [weak owner] in Task { @MainActor [weak owner] in if let owner { work(owner) } } }
    }
    private func tap(_ taps:[(time:Double,intensity:Float,sharpness:Float)],tail:(seconds:Double,intensity:Float)? = nil) {
        guard haptics,let engine = startHaptics() else { return }
        var events = taps.map { t in
            CHHapticEvent(eventType:.hapticTransient,parameters:[
                CHHapticEventParameter(parameterID:.hapticIntensity,value:t.intensity),
                CHHapticEventParameter(parameterID:.hapticSharpness,value:t.sharpness)],relativeTime:t.time)
        }
        if let tail {
            events.append(CHHapticEvent(eventType:.hapticContinuous,parameters:[
                CHHapticEventParameter(parameterID:.hapticIntensity,value:tail.intensity),
                CHHapticEventParameter(parameterID:.hapticSharpness,value:0.12),
                CHHapticEventParameter(parameterID:.decayTime,value:Float(tail.seconds)),
                CHHapticEventParameter(parameterID:.sustained,value:0)],relativeTime:0.012,duration:tail.seconds))
        }
        guard let pattern = try? CHHapticPattern(events:events,parameters:[]),
              let player = try? engine.makePlayer(with:pattern) else { return }
        do { try player.start(atTime:CHHapticTimeImmediate) } catch { running = false }
    }

    // MARK: Audio
    private enum Session { case closed,opening,open }
    private var session = Session.closed
    private var lastSound:Double = 0
    // Activating the session can block, so it never runs on the main thread.
    private func openSession() {
        guard session == .closed else { return }
        session = .opening
        Task { [weak self] in
            let ready = await Task.detached(priority:.userInitiated) { activateAudioSession() }.value
            guard let self else { return }
            self.session = ready ? .open : .closed
            if ready && self.sound { _ = self.startAudio() }
        }
    }
    /// The engine renders silence for as long as it runs. Stop it when nobody
    /// has made a sound for a while. The next sound starts it again.
    func doze(_ now:Double) {
        guard now-lastSound > 12,let audio,audio.isRunning else { return }
        hum.set(level:0,pitch:hum.pitch)
        audio.pause()
    }
    private func startAudio() -> Bool {
        guard session == .open else { openSession(); return false }
        lastSound = CACurrentMediaTime()
        if audio == nil {
            guard let format = AVAudioFormat(standardFormatWithSampleRate:44100,channels:1) else { return false }
            let graph = AVAudioEngine()
            for _ in 0..<4 {
                let node = AVAudioPlayerNode()
                graph.attach(node)
                graph.connect(node,to:graph.mainMixerNode,format:format)
                voices.append(node)
            }
            let source = makeHumNode(hum,format)
            graph.attach(source)
            graph.connect(source,to:graph.mainMixerNode,format:format)
            for tone in Tone.allCases {
                let samples = tone.samples(44100)
                guard let buffer = AVAudioPCMBuffer(pcmFormat:format,frameCapacity:AVAudioFrameCount(samples.count)),
                      let out = buffer.floatChannelData?[0] else { continue }
                for (n,x) in samples.enumerated() { out[n] = x }
                buffer.frameLength = AVAudioFrameCount(samples.count)
                buffers[tone] = buffer
            }
            audio = graph
        }
        guard let audio else { return false }
        if !audio.isRunning {
            audio.prepare()
            do { try audio.start() } catch { session = .closed; return false }
        }
        return true
    }
    private func emit(_ tone:Tone,_ volume:Float) {
        guard sound,startAudio(),let buffer = buffers[tone],!voices.isEmpty else { return }
        voice = (voice+1)%voices.count
        let node = voices[voice]
        node.volume = volume
        node.scheduleBuffer(buffer,at:nil,options:.interrupts,completionHandler:nil)
        node.play()
    }
}

private func activateAudioSession() -> Bool {
    let session = AVAudioSession.sharedInstance()
    do {
        try session.setCategory(.ambient,mode:.default,options:[.mixWithOthers])
        try session.setActive(true)
        return true
    } catch { return false }
}

/// Values shared with the audio thread. Each is a single aligned word and a
/// stale read only delays a change by one buffer.
private final class Hum: @unchecked Sendable {
    let cells = UnsafeMutablePointer<Float>.allocate(capacity:4)
    init() { cells.initialize(repeating:0,count:4); cells[1] = 90; cells[3] = 90 }
    deinit { cells.deallocate() }
    var pitch:Float { cells[1] }
    func set(level:Float,pitch:Float) { cells[0] = level; cells[1] = pitch }
}

private func makeHumNode(_ hum:Hum,_ format:AVAudioFormat) -> AVAudioSourceNode {
    var phase:Float = 0
    return AVAudioSourceNode(format:format) { _,_,count,list in
        let p = hum.cells
        let buffers = UnsafeMutableAudioBufferListPointer(list)
        for n in 0..<Int(count) {
            p[2] += (p[0]-p[2])*0.0009
            p[3] += (p[1]-p[3])*0.0009
            phase += p[3]/44100
            if phase >= 1 { phase -= 1 }
            let w = 2*Float.pi*phase
            let y = p[2]*(sinf(w)+0.42*sinf(2*w)+0.16*sinf(3*w))
            for b in buffers { b.mData?.assumingMemoryBound(to:Float.self)[n] = y }
        }
        return noErr
    }
}

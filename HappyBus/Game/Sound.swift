import AVFoundation

/// Plays the short WAV effects with an AVAudioEngine pool, so rapid notes don't cut each other off.
/// The session category is .ambient: the game respects the iPhone silent switch and mixes with other audio.
final class Sound {
    static let shared = Sound()

    static let effects = ["horn", "door", "ding", "pop", "boing",
                          "note_c4", "note_e4", "note_f4", "note_g4", "note_a4", "note_c5"]

    private let engine = AVAudioEngine()
    private var players: [AVAudioPlayerNode] = []
    private var buffers: [String: AVAudioPCMBuffer] = [:]
    private var nextPlayer = 0

    private init() {
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.ambient, options: [.mixWithOthers])
        try? session.setActive(true)

        for name in Self.effects {
            guard let url = Bundle.main.url(forResource: name, withExtension: "wav"),
                  let file = try? AVAudioFile(forReading: url),
                  let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat,
                                                frameCapacity: AVAudioFrameCount(file.length)),
                  (try? file.read(into: buffer)) != nil else { continue }
            buffers[name] = buffer
        }
        let format = buffers.values.first?.format
        for _ in 0..<8 {
            let p = AVAudioPlayerNode()
            engine.attach(p)
            engine.connect(p, to: engine.mainMixerNode, format: format)
            players.append(p)
        }
        engine.prepare()
        resume()

        NotificationCenter.default.addObserver(forName: .AVAudioEngineConfigurationChange, object: engine,
                                               queue: .main) { [weak self] _ in self?.resume() }
        NotificationCenter.default.addObserver(forName: AVAudioSession.interruptionNotification, object: nil,
                                               queue: .main) { [weak self] note in
            let raw = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt
            if raw == AVAudioSession.InterruptionType.ended.rawValue { self?.resume() }
        }
    }

    func resume() {
        guard !engine.isRunning else { return }
        try? AVAudioSession.sharedInstance().setActive(true)
        try? engine.start()
    }

    func play(_ name: String, volume: Float = 1) {
        guard let buffer = buffers[name], !players.isEmpty else { return }
        if !engine.isRunning { resume() }
        guard engine.isRunning else { return }
        let p = players[nextPlayer]
        nextPlayer = (nextPlayer + 1) % players.count
        p.stop()
        p.volume = volume
        p.scheduleBuffer(buffer, at: nil, options: [], completionHandler: nil)
        p.play()
    }
}

/// "Колёса у автобуса" (public-domain folk tune), in F major. Each collected note plays the next one.
enum Melody {
    static let verse = ["c4", "f4", "f4", "f4", "f4", "a4", "c5", "a4", "f4",
                        "g4", "e4", "c4", "c5", "a4", "f4",
                        "c4", "f4", "f4", "f4", "f4", "a4", "c5", "a4", "f4",
                        "g4", "c4", "c4", "f4"]
}

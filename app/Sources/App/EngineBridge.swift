import AVFoundation
import CoreText
import Foundation

/// Owns the running game. The engine plays the game's own sound; what is
/// played here is the app's: the word the dictionary popup plays.
final class EngineBridge {
    let engine: OpaquePointer
    /// The app is in the background: no frames until it is back.
    private var paused = false
    private let words = AVAudioEngine()
    private let wordPlayer = AVAudioPlayerNode()
    private var wordFormat: AVAudioFormat?

    init(gameFolder: URL) throws {
        let saves = GamePaths.saves
        let work = GamePaths.work
        let compat = Bundle.main.url(forResource: "fate_compat", withExtension: "tjs")
        let hook = Bundle.main.url(forResource: "fate_mining", withExtension: "tjs")
        let touch = Bundle.main.url(forResource: "fate_touch", withExtension: "tjs")
        let autosave = Bundle.main.url(forResource: "fate_autosave", withExtension: "tjs")
        let choices = GamePaths.savesChoices ? Bundle.main.url(forResource: "fate_choices", withExtension: "tjs") : nil
        let keepsPlace = GamePaths.keepsPlace
        let resume = keepsPlace && GamePaths.hasAutosave
        let font = EngineBridge.fallbackFont()
        var err = [CChar](repeating: 0, count: 1024)
        let created: OpaquePointer? = gameFolder.path.withCString { data in
            saves.path.withCString { save in
                work.path.withCString { workDir in
                    EngineBridge.withOptional(compat?.path) { compatPath in
                        EngineBridge.withOptional(hook?.path) { hookPath in
                            EngineBridge.withOptional(touch?.path) { touchPath in
                                EngineBridge.withOptional(font) { fontPath in
                                    EngineBridge.withOptional(autosave?.path) { autosavePath in
                                        EngineBridge.withOptional(choices?.path) { choicesPath in
                                            var cfg = OreConfig(data_dir: data, save_dir: save, work_dir: workDir,
                                                                compat_path: compatPath, hook_path: hookPath,
                                                                touch_path: touchPath, font_path: fontPath,
                                                                autosave_path: autosavePath,
                                                                autosave_lines: keepsPlace ? GamePaths.autosaveLines : 0,
                                                                resume: resume ? 1 : 0,
                                                                choices_path: choicesPath,
                                                                hd: GamePaths.wantsHD ? 1 : 0)
                                            return ore_create(&cfg, &err, Int32(err.count))
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
        guard let created else {
            throw NSError(domain: "FateStayNight", code: 1, userInfo: [NSLocalizedDescriptionKey: String(cString: err)])
        }
        engine = created
        words.attach(wordPlayer)
    }

    deinit {
        words.stop()
        ore_destroy(engine)
    }

    private static func withOptional<R>(_ text: String?, _ body: (UnsafePointer<CChar>?) -> R) -> R {
        guard let text else { return body(nil) }
        return text.withCString { body($0) }
    }

    /// A Japanese font of the system, for text the game draws without one of
    /// its own (the game brings its fonts in its archives).
    private static func fallbackFont() -> String? {
        for name in ["HiraginoSans-W3", "HiraKakuProN-W3", "HiraMinProN-W3"] {
            let font = CTFontCreateWithName(name as CFString, 24, nil)
            if let url = CTFontCopyAttribute(font, kCTFontURLAttribute) as? URL,
               FileManager.default.isReadableFile(atPath: url.path) {
                return url.path
            }
        }
        return nil
    }

    func setPaused(_ paused: Bool) {
        self.paused = paused
        ore_set_paused(engine, paused ? 1 : 0)
        if paused { wordPlayer.stop() }
    }

    /// Nothing to do: the engine keeps its own sound running. Kept for the
    /// places that make sure the game is heard again.
    func resumeAudio() {}

    /// A sound of the app's own beside the game's: the word the dictionary
    /// popup plays (docs/MINING.md). 16-bit samples, `channels` (1 or 2) a
    /// frame, interleaved, at `rate`; nil stops it. False when it does not play.
    @discardableResult
    func playAppSound(_ samples: Data?, channels: Int, rate: Int) -> Bool {
        wordPlayer.stop()
        guard let samples, (1...2).contains(channels), rate > 0, !samples.isEmpty else { return samples == nil }
        let frames = samples.count / 2 / channels
        guard frames > 0,
              let format = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: Double(rate),
                                         channels: AVAudioChannelCount(channels), interleaved: false),
              let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(frames)),
              let data = buffer.floatChannelData else { return false }
        samples.withUnsafeBytes { raw in
            let source = raw.bindMemory(to: Int16.self)
            for channel in 0..<channels {
                for frame in 0..<frames {
                    data[channel][frame] = Float(Int16(littleEndian: source[frame * channels + channel])) / 32768
                }
            }
        }
        buffer.frameLength = AVAudioFrameCount(frames)
        if wordFormat != format {
            words.stop()
            words.disconnectNodeOutput(wordPlayer)
            words.connect(wordPlayer, to: words.mainMixerNode, format: format)
            wordFormat = format
        }
        do {
            if !words.isRunning { try words.start() }
        } catch {
            fputs("word sound: \(error)\n", stderr)
            return false
        }
        wordPlayer.scheduleBuffer(buffer, at: nil, options: .interrupts, completionHandler: nil)
        wordPlayer.play()
        return true
    }
}

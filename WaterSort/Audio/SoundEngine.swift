//
//  SoundEngine.swift
//  WaterSort
//
//  全程序化合成的音效，工程里没有任何音频文件：
//  - 倒水：白噪声过带通 + 慢速起伏，循环播放，进出各有一小段淡变
//  - 通关：上行琶音（C5-E5-G5-C6），每个音带两个谐波和指数衰减
//
//  自己合成的好处是不用管素材版权、ipa 不增体积，
//  而且噪声的频谱和长度随时能调，不像成品音效只能将就。
//

import AVFoundation

final class SoundEngine {
    static let shared = SoundEngine()

    private let engine = AVAudioEngine()
    private let sampleRate = 44_100.0
    private let format: AVAudioFormat

    private let waterNode = AVAudioPlayerNode()
    private let chimeNode = AVAudioPlayerNode()

    /// 三个不同种子的版本，每次倒水随机挑一个，免得一耳朵听出“又是这段”
    private var waterBuffers: [AVAudioPCMBuffer] = []
    private var chimeBuffer: AVAudioPCMBuffer?

    private var isPrepared = false
    private var fadeTask: Task<Void, Never>?

    /// 测试进程和截图里不出声
    private let isSilent: Bool

    private init() {
        format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 1)!
        let env = ProcessInfo.processInfo.environment
        isSilent = env["XCTestConfigurationFilePath"] != nil
            || ProcessInfo.processInfo.arguments.contains("-silent")
    }

    // MARK: - 对外接口

    /// 开始倒水。调用方在动画进入 pouring 时调一次即可。
    func startPour() {
        prepare()
        guard isPrepared, let waterBuffer = waterBuffers.randomElement() else { return }

        fadeTask?.cancel()
        waterNode.stop()
        waterNode.volume = 0
        waterNode.scheduleBuffer(waterBuffer, at: nil, options: .loops)
        waterNode.play()
        fade(waterNode, to: 0.45, over: 0.07)
    }

    /// 断流。用一小段淡出收尾，硬切会有明显的“啪”声。
    func stopPour() {
        guard isPrepared else { return }
        fade(waterNode, to: 0, over: 0.09, thenStop: true)
    }

    /// 通关。
    func playWin() {
        prepare()
        guard isPrepared, let chimeBuffer else { return }

        chimeNode.stop()
        chimeNode.volume = 0.85
        chimeNode.scheduleBuffer(chimeBuffer, at: nil, options: [])
        chimeNode.play()
    }

    // MARK: - 引擎

    private func prepare() {
        guard !isSilent, !isPrepared else { return }

        // .ambient：跟随静音开关，也不会打断用户正在听的音乐
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.ambient, mode: .default)
        try? session.setActive(true)

        engine.attach(waterNode)
        engine.attach(chimeNode)
        engine.connect(waterNode, to: engine.mainMixerNode, format: format)
        engine.connect(chimeNode, to: engine.mainMixerNode, format: format)

        // 优先用录音素材（Resources/water.wav）；读不到才退回自己合成。
        // 合成的水声再怎么调参也到不了真水的层次，玩家的耳朵一秒就能分辨。
        if let recorded = Self.loadRecordedWater() {
            waterBuffers = [recorded]
        } else {
            waterBuffers = (0..<3).compactMap { index in
                makeWater(seed: 0x5EED_2024 &+ UInt64(index) &* 0x9E37_79B9)
            }
        }
        chimeBuffer = makeChime()

        do {
            try engine.start()
            isPrepared = true
        } catch {
            // 起不来就算了，静默降级，别因为音效把游戏搞挂
            isPrepared = false
        }
    }

    /// 从 bundle 里读 `water.wav`。文件是 44.1kHz 单声道，正好是引擎的格式；
    /// 万一换了个别的采样率/声道数，就干脆不用它，别让 scheduleBuffer 崩在 format 不匹配上。
    private static func loadRecordedWater() -> AVAudioPCMBuffer? {
        let urls: [URL?] = [
            Bundle.main.url(forResource: "water", withExtension: "wav"),
            Bundle.main.url(forResource: "water", withExtension: "wav", subdirectory: "Resources"),
            Bundle.main.url(forResource: "water", withExtension: "wav", subdirectory: "Audio")
        ]
        guard let url = urls.compactMap({ $0 }).first,
              let file = try? AVAudioFile(forReading: url) else { return nil }

        let frames = AVAudioFrameCount(file.length)
        guard frames > 0,
              let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: frames),
              (try? file.read(into: buffer)) != nil,
              buffer.format.sampleRate == 44_100,
              buffer.format.channelCount == 1 else { return nil }
        return buffer
    }

    private func fade(
        _ node: AVAudioPlayerNode,
        to target: Float,
        over seconds: Double,
        thenStop: Bool = false
    ) {
        fadeTask?.cancel()
        let from = node.volume
        let steps = max(1, Int(seconds * 60))
        fadeTask = Task { @MainActor in
            for step in 1...steps {
                if Task.isCancelled { return }
                node.volume = from + (target - from) * Float(step) / Float(steps)
                try? await Task.sleep(nanoseconds: UInt64(seconds / Double(steps) * 1_000_000_000))
            }
            if thenStop, !Task.isCancelled {
                node.stop()
            }
        }
    }

    #if DEBUG
    /// 把两只合成好的 buffer 落成 wav，方便在电脑上核对频谱和包络。
    /// 音效听不出来对不对劲的时候，只能靠看数据。
    func dumpSamples(to directory: URL) {
        prepare()
        let settings: [String: Any] = [
            AVFormatIDKey: kAudioFormatLinearPCM,
            AVSampleRateKey: sampleRate,
            AVNumberOfChannelsKey: 1,
            AVLinearPCMBitDepthKey: 32,
            AVLinearPCMIsFloatKey: true,
            AVLinearPCMIsBigEndianKey: false
        ]

        var exports: [(String, AVAudioPCMBuffer?)] = waterBuffers.enumerated().map { ("water\($0.offset)", $0.element) }
        exports.append(("chime", chimeBuffer))

        for (name, buffer) in exports {
            guard let buffer else { continue }
            let url = directory.appendingPathComponent("\(name).wav")
            try? FileManager.default.removeItem(at: url)
            guard let file = try? AVAudioFile(forWriting: url, settings: settings) else { continue }
            try? file.write(from: buffer)
        }
    }
    #endif

    // MARK: - 合成

    private func makeBuffer(seconds: Double, _ sample: (Double) -> Double) -> AVAudioPCMBuffer? {
        let frames = AVAudioFrameCount(seconds * sampleRate)
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames),
              let channel = buffer.floatChannelData?[0] else { return nil }

        buffer.frameLength = frames
        for index in 0..<Int(frames) {
            let value = sample(Double(index) / sampleRate)
            channel[index] = Float(max(-1, min(1, value)))
        }
        return buffer
    }

    /// 水声：两级低通差出来的带通噪声 + 一点低频腔体共鸣，
    /// 再乘一个慢速起伏，听感才像“一股水”而不是电视雪花。
    /// 水声 = 一层很轻的低频底噪 + 一串“气泡”。
    /// 让人觉得“这是水”的从来不是噪声本身，而是气泡：每个气泡是一个
    /// 频率从高往下滑、指数衰减的短正弦，几十毫秒一颗，间隔不规律。
    /// 纯带通噪声听起来只会像电视雪花或者水龙头没关。
    private func makeWater(seed: UInt64) -> AVAudioPCMBuffer? {
        let seconds = 1.6
        let count = Int(seconds * sampleRate)
        var samples = [Double](repeating: 0, count: count)
        var rng = SplitMix(seed: seed)

        // 水声的低频才是“厚度”。上一版把能量全塞在 1–2kHz，
        // 那个频段人耳最敏感，所以听着又尖又吵。
        var low1 = 0.0
        var low2 = 0.0
        var mid1 = 0.0
        var mid1b = 0.0
        var mid2 = 0.0

        for index in 0..<count {
            let t = Double(index) / sampleRate
            let white = rng.next() * 2 - 1

            // 低频：两级低通 ~320Hz，水流的“闷”
            low1 += (white - low1) * 0.045
            low2 += (low1 - low2) * 0.045

            // 中频：420–1500Hz 带通。这里也必须两级串联，
            // 一阶低通在 4kHz 以上还漏着能量，放大之后就是刺耳的“嘶”
            mid1 += (white - mid1) * 0.16
            mid1b += (mid1 - mid1b) * 0.16
            mid2 += (mid1b - mid2) * 0.045

            // 水流强弱：1–3Hz 慢起伏，两个频率相乘，免得听着像呼吸
            let slow = 0.55 + 0.45
                * (0.5 + 0.5 * sin(2 * .pi * 1.3 * t))
                * (0.55 + 0.45 * sin(2 * .pi * 3.1 * t + 2.0))

            samples[index] += (low2 * 1.3 + (mid1b - mid2) * 1.9) * slow
        }

        // 气泡：稀疏一点，频率压到 380–1100，才像水下冒泡而不是响板
        var cursor = 0.0
        while cursor < seconds {
            cursor += 0.012 + rng.next() * 0.055
            let start = Int(cursor * sampleRate)
            guard start < count - 64 else { continue }

            let freq = 380 + rng.next() * 620
            let tau = 0.012 + rng.next() * 0.030
            let amp = 0.2 + rng.next() * 0.8
            let length = min(Int(tau * 7 * sampleRate), count - start)

            var phase = 0.0
            for k in 0..<length {
                let tt = Double(k) / sampleRate
                // 气泡被压扁时音高往下滑，这一下滑动才是“啵”
                let f = freq * (0.68 + 0.32 * exp(-tt / (tau * 1.6)))
                phase += 2 * .pi * f / sampleRate
                samples[start + k] += sin(phase) * exp(-tt / tau) * amp * 0.14
            }
        }

        // 首尾交叉淡化，循环点不会“咔”
        let fade = Int(0.04 * sampleRate)
        for index in 0..<fade {
            let weight = Double(index) / Double(fade)
            samples[index] = samples[index] * weight + samples[count - fade + index] * (1 - weight)
        }
        let usable = count - fade

        var peak = 0.0
        for index in 0..<usable { peak = max(peak, abs(samples[index])) }
        let gain = peak > 0 ? 0.6 / peak : 0

        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(usable)),
              let channel = buffer.floatChannelData?[0] else { return nil }
        buffer.frameLength = AVAudioFrameCount(usable)
        for index in 0..<usable {
            channel[index] = Float(max(-1, min(1, samples[index] * gain)))
        }
        return buffer
    }

    /// 通关：四个音一个接一个，最后一个拖长一点当收尾。
    private func makeChime() -> AVAudioPCMBuffer? {
        let notes: [(freq: Double, start: Double, length: Double)] = [
            (523.25, 0.000, 0.55),
            (659.25, 0.085, 0.55),
            (783.99, 0.170, 0.60),
            (1046.50, 0.265, 1.05)
        ]
        let seconds = 1.45

        return makeBuffer(seconds: seconds) { t in
            var sum = 0.0
            for note in notes {
                let local = t - note.start
                guard local >= 0, local < note.length + 0.4 else { continue }

                let attack = min(1, local / 0.006)
                let decay = exp(-local * 4.6)
                let w = 2 * .pi * note.freq
                let tone = sin(w * local)
                    + 0.30 * sin(2 * w * local)
                    + 0.10 * sin(3 * w * local)
                sum += tone * decay * attack * 0.28
            }
            return sum
        }
    }

}

/// 固定种子的伪随机数：每次启动合成出来的水声完全一样，调参时才有可比性。
private struct SplitMix {
    var state: UInt64

    init(seed: UInt64) {
        state = seed
    }

    mutating func next() -> Double {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        z = z ^ (z >> 31)
        return Double(z >> 11) / 9_007_199_254_740_992.0
    }
}

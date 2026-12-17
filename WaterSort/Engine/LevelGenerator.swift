//
//  LevelGenerator.swift
//  WaterSort
//
//  出题策略：随机均分 -> 排除“开局就有整瓶完成” -> 求解器验证可解 -> 才发给玩家。
//  随机洗牌对“颜色数 + 2 个空瓶”这种配置本就可解率极高，通常一两次就能过。
//

import Foundation

struct LevelGenerator {
    private let maxAttempts = 40

    func makeBoard(config: LevelConfig) -> PuzzleBoard {
        var rng = SystemRandomNumberGenerator()
        return makeBoard(config: config, rng: &rng)
    }

    /// 同一关永远出同一副牌：种子由关号决定。
    /// 有了选关之后这点很重要——折回第 5 关，回来的必须是当初那道题，
    /// 否则"关卡"就退化成"随机一局"，重打也没有可比性。
    func makeBoard(level: Int) -> PuzzleBoard {
        var rng = SeededGenerator(seed: Self.seed(forLevel: level))
        return makeBoard(config: LevelConfig.forLevel(level), rng: &rng)
    }

    static func seed(forLevel level: Int) -> UInt64 {
        UInt64(truncatingIfNeeded: level) &* 0x9E37_79B9_7F4A_7C15 &+ 0x5EED_0000_0001
    }

    func makeBoard<R: RandomNumberGenerator>(config: LevelConfig, rng: inout R) -> PuzzleBoard {
        var workingConfig = config

        // 极端情况下逐级降难度，保证一定能出题。
        while workingConfig.colors > 2 {
            if let board = attempt(workingConfig, rng: &rng) { return board }
            workingConfig = LevelConfig(level: workingConfig.level,
                                        colors: workingConfig.colors - 1,
                                        capacity: workingConfig.capacity,
                                        empties: workingConfig.empties)
        }
        return fallback(config: workingConfig)
    }

    // MARK: - 私有

    private func attempt<R: RandomNumberGenerator>(_ config: LevelConfig, rng: inout R) -> PuzzleBoard? {
        for _ in 0..<maxAttempts {
            let pool = (0..<config.colors)
                .flatMap { Array(repeating: $0, count: config.capacity) }
                .shuffled(using: &rng)

            var bottles: [Bottle] = []
            for i in 0..<config.colors {
                let start = i * config.capacity
                bottles.append(Bottle(id: i,
                                      colors: Array(pool[start..<start + config.capacity]),
                                      capacity: config.capacity))
            }
            for i in 0..<config.empties {
                bottles.append(Bottle(id: config.colors + i, colors: [], capacity: config.capacity))
            }

            // 开局就摆着一瓶完成态，看起来就很傻。
            guard bottles.allSatisfy({ !$0.isComplete }) else { continue }

            let board = PuzzleBoard(bottles: bottles, capacity: config.capacity)
            guard board.availableMoves().count >= 2 else { continue }
            guard PuzzleSolver.solve(board) != nil else { continue }
            return board
        }
        return nil
    }

    /// 保底方案：每种颜色拆成两瓶各 2 层。永远可解，只是很简单。
    private func fallback(config: LevelConfig) -> PuzzleBoard {
        var bottles: [Bottle] = []
        var id = 0
        for color in 0..<config.colors {
            let half = config.capacity / 2
            bottles.append(Bottle(id: id, colors: Array(repeating: color, count: half), capacity: config.capacity))
            id += 1
            bottles.append(Bottle(id: id, colors: Array(repeating: color, count: half), capacity: config.capacity))
            id += 1
        }
        for _ in 0..<config.empties {
            bottles.append(Bottle(id: id, colors: [], capacity: config.capacity))
            id += 1
        }
        return PuzzleBoard(bottles: bottles, capacity: config.capacity)
    }
}
/// 可复现的随机源（SplitMix64）。关号喂进来，同一关每次洗出来的牌完全一致。
struct SeededGenerator: RandomNumberGenerator {
    private var state: UInt64

    init(seed: UInt64) {
        self.state = seed == 0 ? 0x9E37_79B9_7F4A_7C15 : seed
    }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}

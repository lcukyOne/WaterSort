//
//  LevelConfig.swift
//  WaterSort
//
//  难度曲线：颜色数从 3 涨到 12，每两关加一种颜色。
//

import Foundation

struct LevelConfig: Hashable, Sendable {
    let level: Int
    let colors: Int
    let capacity: Int
    let empties: Int

    var bottleCount: Int { colors + empties }

    static func forLevel(_ level: Int) -> LevelConfig {
        let clamped = max(1, level)
        let colorCount = min(3 + (clamped - 1) / 2, Palette.all.count)
        return LevelConfig(level: clamped, colors: colorCount, capacity: 4, empties: 2)
    }
}
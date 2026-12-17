//
//  PuzzleBoard.swift
//  WaterSort
//
//  一局棋盘的纯逻辑，不依赖任何 UI，方便单测与求解器复用。
//

import Foundation

struct PuzzleBoard: Sendable, Equatable {
    private(set) var bottles: [Bottle]
    let capacity: Int

    init(bottles: [Bottle], capacity: Int = 4) {
        self.bottles = bottles
        self.capacity = capacity
    }

    var count: Int { bottles.count }
    var indices: Range<Int> { bottles.indices }

    subscript(index: Int) -> Bottle { bottles[index] }

    var isEmptyBoard: Bool { bottles.isEmpty }

    /// 全部试管要么为空，要么装满单一颜色。
    var isSolved: Bool {
        bottles.allSatisfy { $0.isEmpty || $0.isComplete }
    }

    // MARK: - 规则

    /// 能否从 from 倒向 to。
    /// 三条硬规则：目标有空位、目标为空或顶部同色、源瓶顶部有液体。
    func canPour(from: Int, to: Int) -> Bool {
        guard bottles.indices.contains(from),
              bottles.indices.contains(to),
              from != to else { return false }

        let source = bottles[from]
        let target = bottles[to]

        guard let run = source.topRun else { return false }   // 源瓶空的
        guard source.isComplete == false else { return false } // 已完成的瓶子不允许再动，避免“手滑毁掉一关”
        guard target.freeSpace > 0 else { return false }
        guard target.isEmpty || target.topColor == run.color else { return false }

        // 整瓶只有一种颜色却往空瓶里倒，纯属浪费步数，直接判非法。
        if target.isEmpty && run.count == source.colors.count { return false }

        return true
    }

    /// 执行倒水，成功返回这一步的记录。非法时返回 nil 且不改变状态。
    @discardableResult
    mutating func pour(from: Int, to: Int) -> Move? {
        guard canPour(from: from, to: to) else { return nil }
        guard let run = bottles[from].topRun else { return nil }

        let amount = min(run.count, bottles[to].freeSpace)
        bottles[from].removeTop(amount)
        bottles[to].append(run.color, count: amount)
        return Move(from: from, to: to, color: run.color, count: amount)
    }

    // MARK: - 状态快照（撤销用）

    func snapshot() -> [[Int]] {
        bottles.map(\.colors)
    }

    mutating func restore(_ snapshot: [[Int]]) {
        guard snapshot.count == bottles.count else { return }
        for i in bottles.indices {
            bottles[i] = Bottle(id: bottles[i].id, colors: snapshot[i], capacity: capacity)
        }
    }

    /// 当前可行动作，供求解器与“提示”使用。
    func availableMoves() -> [Move] {
        var result: [Move] = []
        for from in bottles.indices {
            guard let run = bottles[from].topRun else { continue }
            for to in bottles.indices where to != from {
                guard canPour(from: from, to: to) else { continue }
                let amount = min(run.count, bottles[to].freeSpace)
                result.append(Move(from: from, to: to, color: run.color, count: amount))
            }
        }
        return result
    }
}
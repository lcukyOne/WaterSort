//
//  Bottle.swift
//  WaterSort
//
//  一支试管。colors 从底到顶排列，colors[0] 是最下层。
//

import Foundation

struct Bottle: Identifiable, Hashable, Sendable {
    let id: Int
    private(set) var colors: [Int]
    let capacity: Int

    init(id: Int, colors: [Int] = [], capacity: Int = 4) {
        self.id = id
        self.colors = colors
        self.capacity = capacity
    }

    var isEmpty: Bool { colors.isEmpty }
    var isFull: Bool { colors.count >= capacity }
    var freeSpace: Int { max(0, capacity - colors.count) }
    var topColor: Int? { colors.last }

    /// 顶部连续同色段：(颜色, 层数)。空瓶返回 nil。
    var topRun: (color: Int, count: Int)? {
        guard let top = colors.last else { return nil }
        var count = 0
        for c in colors.reversed() {
            guard c == top else { break }
            count += 1
        }
        return (top, count)
    }

    /// 满瓶且只有一种颜色，才算真正完成；半瓶同色不算。
    var isComplete: Bool {
        colors.count == capacity && Set(colors).count == 1
    }

    // MARK: - 内部使用

    mutating func removeTop(_ n: Int) {
        colors.removeLast(min(n, colors.count))
    }

    mutating func append(_ color: Int, count: Int) {
        colors.append(contentsOf: repeatElement(color, count: count))
    }
}
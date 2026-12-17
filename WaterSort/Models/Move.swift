//
//  Move.swift
//  WaterSort
//

import Foundation

/// 一次成功的倒水记录。count 为实际倒出的层数（可能被目标瓶剩余空间截断）。
struct Move: Hashable, Sendable {
    let from: Int
    let to: Int
    let color: Int
    let count: Int
}
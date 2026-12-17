//
//  ActivePour.swift
//  WaterSort
//
//  一次倒水的动画上下文。渲染层根据它决定：哪支管子倾斜、水流画在哪、液面停在几层。
//

import Foundation

struct ActivePour: Identifiable, Equatable {
    enum Phase: Equatable {
        case tilting    // 抬起、转向目标
        case pouring    // 液体流出，两边液面同时变化
        case settling   // 断开水流，管子回正
    }

    let id = UUID()
    let move: Move
    var phase: Phase
    let before: PuzzleBoard
    let after: PuzzleBoard

    var source: Int { move.from }
    var target: Int { move.to }
}
//
//  PuzzleSolver.swift
//  WaterSort
//
//  深度优先 + 状态去重。用途有两个：出题时验证关卡可解、游戏中给一步提示。
//  说明：DFS 找到的不一定是最优解，但速度快、内存小，对 12 色以内足够。
//  如果要“最少步数”，把 stack 换成 A*（启发函数 = 断色层数）即可。
//

import Foundation

enum PuzzleSolver {
    struct Solution {
        let moves: [Move]
        let expansions: Int
    }

    /// maxExpansions 用于兜底，防止极端关卡把主线程算死。
    static func solve(_ board: PuzzleBoard,
                      maxExpansions: Int = 300_000,
                      maxDepth: Int = 220) -> Solution? {
        var visited: Set<String> = [key(board.bottles)]
        var expansions = 0

        func dfs(_ current: PuzzleBoard, depth: Int) -> [Move]? {
            if current.isSolved { return [] }
            if expansions >= maxExpansions || depth >= maxDepth { return nil }

            for move in orderedMoves(current) {
                var next = current
                guard next.pour(from: move.from, to: move.to) != nil else { continue }

                let stateKey = key(next.bottles)
                guard visited.insert(stateKey).inserted else { continue }

                expansions += 1
                if let rest = dfs(next, depth: depth + 1) {
                    return [move] + rest
                }
            }
            return nil
        }

        guard let moves = dfs(board, depth: 0) else { return nil }
        return Solution(moves: moves, expansions: expansions)
    }

    /// 只给下一步提示。
    static func hint(_ board: PuzzleBoard) -> Move? {
        solve(board)?.moves.first
    }

    // MARK: - 私有

    /// 步序优化：能合并同色的优先，其次是能补满一瓶的，最后才是倒进空瓶。
    private static func orderedMoves(_ board: PuzzleBoard) -> [Move] {
        board.availableMoves().sorted { lhs, rhs in
            score(lhs, board) > score(rhs, board)
        }
    }

    private static func score(_ move: Move, _ board: PuzzleBoard) -> Int {
        let target = board[move.to]
        var value = target.isEmpty ? 0 : 5
        if target.colors.count + move.count == target.capacity { value += 3 }
        if board[move.from].colors.count == move.count { value += 1 } // 倒空一瓶，腾出空位
        return value
    }

    /// 规范化状态：试管内部顺序有意义，试管之间无意义，所以按字符串排序后拼接。
    private static func key(_ bottles: [Bottle]) -> String {
        var parts: [String] = []
        parts.reserveCapacity(bottles.count)
        for bottle in bottles {
            var scalars = String.UnicodeScalarView()
            for c in bottle.colors {
                if let scalar = UnicodeScalar(65 + c) { scalars.append(scalar) }
            }
            parts.append(String(scalars))
        }
        parts.sort()
        return parts.joined(separator: "|")
    }
}
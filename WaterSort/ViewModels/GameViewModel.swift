//
//  GameViewModel.swift
//  WaterSort
//
//  只管游戏流程：选瓶、倒水、撤销、提示、关卡推进，以及倒水动画的三段时序。
//  规则判断全部下沉到 PuzzleBoard，这里不做逻辑。
//

import Foundation
import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

@MainActor
final class GameViewModel: ObservableObject {
    @Published private(set) var board: PuzzleBoard
    @Published private(set) var level: Int
    @Published private(set) var moveCount: Int = 0
    /// 已解锁的最大关卡（选关面板能点到几）。只在通关时前进，光是进关不算。
    @Published private(set) var bestLevel: Int
    /// 最高通关关。用来在选关面板上打勾，也防止在旧关重刷时把进度改乱。
    @Published private(set) var solvedLevel: Int
    @Published private(set) var isSolved: Bool = false
    @Published private(set) var lastMove: Move?
    @Published var selected: Int?

    @Published private(set) var activePour: ActivePour?
    @Published private(set) var hint: Move?
    @Published private(set) var isThinking = false
    /// 最近一次"点了但倒不了"的瓶子，用来抖一下给反馈。
    @Published private(set) var rejection: Rejection?

    struct Rejection: Equatable {
        let bottle: Int
        let token: Int
    }

    private let generator = LevelGenerator()
    private let animatesPours: Bool
    private var initialBottles: [Bottle]
    private var history: [[[Int]]] = []
    private var hintTask: Task<Void, Never>?
    private var pourTask: Task<Void, Never>?
    private var rejectionCount = 0

    private static let bestLevelKey = "WaterSort.bestLevel"
    private static let solvedLevelKey = "WaterSort.solvedLevel"

    /// 动画时长倍率，调试时用 `-pourSpeed 4` 放慢，方便看细节。
    private static var speedScale: Double {
        // 直接读启动参数：UserDefaults 的 NSArgumentDomain 在模拟器里不总是拿到值，
        // 之前 `-pourSpeed 60` 完全没生效，倒水还是 0.96s 一口气跑完，截图永远抓不准。
        let args = ProcessInfo.processInfo.arguments
        if let index = args.firstIndex(of: "-pourSpeed"),
           index + 1 < args.count,
           let value = Double(args[index + 1]), value > 0 {
            return value
        }
        return 1
    }

    init(startLevel: Int? = nil, animatesPours: Bool = true) {
        let defaults = UserDefaults.standard
        let storedUnlocked = defaults.integer(forKey: Self.bestLevelKey)
        let storedSolved = defaults.integer(forKey: Self.solvedLevelKey)
        #if DEBUG
        let debugLevel = Self.debugStartLevel()
        let demoBoard = Self.debugDemoBoard()
        #else
        let debugLevel: Int? = nil
        let demoBoard: PuzzleBoard? = nil
        #endif
        let start = max(1, startLevel ?? debugLevel ?? max(storedUnlocked, 1))
        let unlocked = max(storedUnlocked, start, 1)
        // 老版本没有 solvedLevel 这个键，只记了"到过哪一关"。那种情况下把
        // 已解锁范围的前面都当成已通关，最后一关留空，看起来最合理。
        let solved = min(max(storedSolved, unlocked - 1), unlocked)
        let generated = demoBoard ?? LevelGenerator().makeBoard(config: LevelConfig.forLevel(start))

        self.board = generated
        self.initialBottles = generated.bottles
        self.level = start
        self.bestLevel = unlocked
        self.solvedLevel = solved
        self.animatesPours = animatesPours
    }

    /// 测试用：直接指定一副牌，不走出题器。
    init(board: PuzzleBoard, level: Int = 1, animatesPours: Bool = true) {
        self.board = board
        self.initialBottles = board.bottles
        self.level = level
        self.bestLevel = level
        self.solvedLevel = max(0, level - 1)
        self.animatesPours = animatesPours
    }

    var canUndo: Bool { !history.isEmpty && !isSolved && activePour == nil }
    var isBusy: Bool { activePour != nil }

    /// 抬起 + 倒水的 0.72s 里不接受点击；最后回正阶段棋盘已经落定，可以直接下一次操作。
    var isInputLocked: Bool {
        guard let activePour else { return false }
        return activePour.phase != .settling
    }

    // MARK: - 交互

    func tap(_ index: Int) {
        guard !isSolved, !isInputLocked, board.indices.contains(index) else { return }
        clearHint()

        guard let current = selected else {
            // 空瓶/已完成的瓶子不能当起点，点了给一次反馈，别让人以为没点到。
            guard canPickUp(index) else {
                if !board[index].isEmpty { reject(index) }
                return
            }
            selected = index
            Haptics.select()
            return
        }

        if current == index {
            selected = nil
            return
        }

        if board.canPour(from: current, to: index) {
            performPour(from: current, to: index)
            return
        }

        // 倒不过去时不要顺手把选中抢走：只有这一瓶自己还能当起点才换选中，
        // 否则保留原来的选中（玩家本来就想往这里倒），抖一下表示"这一下不行"。
        if canPickUp(index) {
            selected = index
            Haptics.select()
        } else {
            reject(index)
        }
    }

    /// 这一瓶能不能作为"拿起"的起点：非空、未完成，且至少还有一步能走。
    private func canPickUp(_ index: Int) -> Bool {
        let bottle = board[index]
        guard !bottle.isEmpty, !bottle.isComplete else { return false }
        return board.availableMoves().contains { $0.from == index }
    }

    private func reject(_ index: Int) {
        rejectionCount += 1
        rejection = Rejection(bottle: index, token: rejectionCount)
        Haptics.reject()
    }

    func undo() {
        guard canUndo else { return }
        if let snapshot = history.popLast() {
            board.restore(snapshot)
            moveCount = max(0, moveCount - 1)
            isSolved = false
            selected = nil
            lastMove = nil
            clearHint()
            Haptics.tap()
        }
    }

    func restart() {
        cancelPour()
        board = PuzzleBoard(bottles: initialBottles, capacity: board.capacity)
        history.removeAll()
        moveCount = 0
        isSolved = false
        selected = nil
        lastMove = nil
        clearHint()
    }

    func nextLevel() {
        start(level: level + 1)
    }

    func start(level newLevel: Int) {
        cancelPour()
        hintTask?.cancel()
        isThinking = false
        hint = nil
        lastMove = nil
        selected = nil
        history.removeAll()
        moveCount = 0
        isSolved = false

        self.level = max(1, newLevel)
        let generated = generator.makeBoard(level: self.level)
        board = generated
        initialBottles = generated.bottles
    }

    /// 通关只在一个地方记：解锁下一关 + 记下最高通关。
    /// 回到旧关重打不会倒退，replay 已通关的关也不会重复解锁。
    private func markSolved() {
        isSolved = true

        if level > solvedLevel {
            solvedLevel = level
            UserDefaults.standard.set(solvedLevel, forKey: Self.solvedLevelKey)
        }
        let nextUnlocked = level + 1
        if nextUnlocked > bestLevel {
            bestLevel = nextUnlocked
            UserDefaults.standard.set(bestLevel, forKey: Self.bestLevelKey)
        }

        Haptics.success()
        SoundEngine.shared.playWin()
    }

    /// 提示在后台算，避免 12 色关卡卡住界面。
    func requestHint() {
        guard !isSolved, !isThinking, activePour == nil, hint == nil else { return }
        isThinking = true
        let snapshot = board

        hintTask = Task { [weak self] in
            let move = await Task.detached(priority: .userInitiated) {
                PuzzleSolver.hint(snapshot)
            }.value
            guard let self, !Task.isCancelled else { return }
            self.hint = move
            self.isThinking = false
            if move == nil { self.selected = nil }
        }
    }

    // MARK: - 倒水

    private func performPour(from: Int, to: Int) {
        history.append(board.snapshot())

        var next = board
        guard let move = next.pour(from: from, to: to) else {
            history.removeLast()
            return
        }

        lastMove = move
        selected = nil
        Haptics.pour()

        guard animatesPours else {
            board = next
            moveCount += 1
            if board.isSolved { markSolved() }
            return
        }

        let active = ActivePour(move: move, phase: .tilting, before: board, after: next)
        activePour = active
        run(active)
    }

    /// 三段时序：抬起倾斜 → 液体转移 → 断流回正，最后才把棋盘状态落定。
    private func run(_ active: ActivePour) {
        pourTask?.cancel()
        pourTask = Task { [weak self] in
            let scale = Self.speedScale

            try? await Task.sleep(nanoseconds: UInt64(280_000_000 * scale))
            guard let self, self.isCurrent(active) else { return }
            self.activePour?.phase = .pouring

            // 截图/肉眼核对用：`-freezepour` 把画面定格在倒水中途（永不落定）。
            if ProcessInfo.processInfo.arguments.contains("-freezepour") { return }

            SoundEngine.shared.startPour()

            try? await Task.sleep(nanoseconds: UInt64(440_000_000 * scale))
            guard self.isCurrent(active) else { return }
            self.activePour?.phase = .settling
            SoundEngine.shared.stopPour()
            self.board = active.after
            self.moveCount += 1
            if self.board.isSolved { self.markSolved() }

            try? await Task.sleep(nanoseconds: UInt64(240_000_000 * scale))
            guard self.isCurrent(active) else { return }
            self.activePour = nil
        }
    }

    private func isCurrent(_ pour: ActivePour) -> Bool {
        activePour?.id == pour.id
    }

    private func cancelPour() {
        pourTask?.cancel()
        pourTask = nil
        activePour = nil
        SoundEngine.shared.stopPour()
    }

    private func clearHint() {
        hintTask?.cancel()
        hintTask = nil
        isThinking = false
        hint = nil
    }

    #if DEBUG
    /// 调试用：`-level 12` 直接从第 12 关开局，截图方便。
    private static func debugStartLevel() -> Int? {
        #if DEBUG
        let args = ProcessInfo.processInfo.arguments
        if let index = args.firstIndex(of: "-level"), args.count > index + 1,
           let level = Int(args[index + 1]), level > 0 {
            return level
        }
        #endif
        return nil
    }

    /// 调试用固定牌型：`-demoboard` 启动。每层颜色都不同，方便肉眼核对“倒出来的到底是不是瓶口那层”。
    private static func debugDemoBoard() -> PuzzleBoard? {
        let args = ProcessInfo.processInfo.arguments
        guard args.contains("-demoboard") else { return nil }
        if args.contains("-demoboardcross") {
            // 跨行向上牌型：第二排有货、第一排有空瓶，专门看"从下往上倒"
            return PuzzleBoard(bottles: [
                Bottle(id: 0, colors: []),             // 第一排空瓶，接得住
                Bottle(id: 1, colors: [1, 1, 2, 2]),
                Bottle(id: 2, colors: [2, 2]),
                Bottle(id: 3, colors: [3, 3, 0, 0]),   // 第二排，瓶口两层青柠
                Bottle(id: 4, colors: [0, 0])
            ])
        }
        return PuzzleBoard(bottles: [
            Bottle(id: 0, colors: [0, 0, 1, 3]),   // 底红红橙、瓶口青柠
            Bottle(id: 1, colors: [3]),            // 顶部青柠，能接住
            Bottle(id: 2, colors: [1, 1, 2, 2]),
            Bottle(id: 3, colors: []),
            Bottle(id: 4, colors: [])
        ])
    }

    /// 调试用：自动走一步合法棋，配合 `-autopour` 启动参数看动画。优先选同一行的两步，画面更典型。
    func debugAutoPour() {
        guard activePour == nil else { return }
        let moves = board.availableMoves()
        guard let fallback = moves.first else { return }

        let rows = BoardView.splitIntoRows(board.bottles)
        func rowIndex(of id: Int) -> Int? {
            rows.firstIndex { $0.contains { $0.id == id } }
        }
        let cross = ProcessInfo.processInfo.arguments.contains("-autopourcross")
        let move = cross
            ? (moves.first { (rowIndex(of: $0.from) ?? 0) > (rowIndex(of: $0.to) ?? 0) } ?? fallback)
            : (moves.first { rowIndex(of: $0.from) == rowIndex(of: $0.to) } ?? fallback)
        print("[autopour] from=\(move.from) to=\(move.to) color=\(move.color) count=\(move.count)")
        performPour(from: move.from, to: move.to)
    }
    #endif
}

// MARK: - 触觉反馈

enum Haptics {
    static func select() {
        #if canImport(UIKit)
        UIImpactFeedbackGenerator(style: .light).impactOccurred(intensity: 0.6)
        #endif
    }

    static func pour() {
        #if canImport(UIKit)
        UIImpactFeedbackGenerator(style: .medium).impactOccurred(intensity: 0.7)
        #endif
    }

    static func tap() {
        #if canImport(UIKit)
        UIImpactFeedbackGenerator(style: .soft).impactOccurred()
        #endif
    }

    /// 点了但这一步不成立：短促的“拒绝”反馈，比静默无反应清楚。
    static func reject() {
        #if canImport(UIKit)
        UIImpactFeedbackGenerator(style: .rigid).impactOccurred(intensity: 0.9)
        #endif
    }

    static func success() {
        #if canImport(UIKit)
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        #endif
    }
}
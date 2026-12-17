//
//  WaterSortTests.swift
//  WaterSortTests
//
//  规则、倒水、撤销、出题可解性、求解器。
//

import XCTest
@testable import WaterSort

final class WaterSortTests: XCTestCase {

    // MARK: - 倒水规则

    func testPourSameColorOnly() {
        var board = PuzzleBoard(bottles: [
            Bottle(id: 0, colors: [1, 1, 2]),
            Bottle(id: 1, colors: [2])
        ])
        // 顶部 2 倒到顶部 2 上，合法
        XCTAssertTrue(board.canPour(from: 0, to: 1))
        let move = board.pour(from: 0, to: 1)
        XCTAssertEqual(move?.count, 1)
        XCTAssertEqual(board[0].colors, [1, 1])
        XCTAssertEqual(board[1].colors, [2, 2])
    }

    func testPourDifferentColorIsRejected() {
        var board = PuzzleBoard(bottles: [
            Bottle(id: 0, colors: [3, 1]),
            Bottle(id: 1, colors: [2])
        ])
        XCTAssertFalse(board.canPour(from: 0, to: 1))
        XCTAssertNil(board.pour(from: 0, to: 1))
        XCTAssertEqual(board[0].colors, [3, 1])
    }

    func testPourIntoFullBottleIsRejected() {
        let board = PuzzleBoard(bottles: [
            Bottle(id: 0, colors: [1]),
            Bottle(id: 1, colors: [1, 1, 1, 1])
        ])
        XCTAssertFalse(board.canPour(from: 0, to: 1))
    }

    func testPourIsTruncatedByFreeSpace() {
        var board = PuzzleBoard(bottles: [
            Bottle(id: 0, colors: [5, 5, 5]),
            Bottle(id: 1, colors: [5, 5, 5])
        ])
        let move = board.pour(from: 0, to: 1)
        XCTAssertEqual(move?.count, 1, "目标只剩 1 层空间，只能倒 1 层")
        XCTAssertEqual(board[1].colors, [5, 5, 5, 5])
    }

    func testWholeSingleColorIntoEmptyBottleIsWasteful() {
        let board = PuzzleBoard(bottles: [
            Bottle(id: 0, colors: [7, 7]),
            Bottle(id: 1, colors: [])
        ])
        XCTAssertFalse(board.canPour(from: 0, to: 1), "整瓶同色倒空瓶没有意义，应当直接拒绝")
    }

    func testCannotMoveFromCompletedBottle() {
        let board = PuzzleBoard(bottles: [
            Bottle(id: 0, colors: [4, 4, 4, 4]),
            Bottle(id: 1, colors: [])
        ])
        XCTAssertFalse(board.canPour(from: 0, to: 1))
    }

    // MARK: - 完成判定

    func testHalfSingleColorIsNotComplete() {
        let board = PuzzleBoard(bottles: [
            Bottle(id: 0, colors: [2, 2]),
            Bottle(id: 1, colors: [])
        ])
        XCTAssertFalse(board.isSolved)
    }

    func testSolvedState() {
        let board = PuzzleBoard(bottles: [
            Bottle(id: 0, colors: [2, 2, 2, 2]),
            Bottle(id: 1, colors: [])
        ])
        XCTAssertTrue(board.isSolved)
    }

    // MARK: - 撤销

    @MainActor
    func testUndoRestoresPreviousState() {
        let viewModel = GameViewModel(startLevel: 1, animatesPours: false)
        let firstSource = viewModel.board.bottles.firstIndex { !$0.isEmpty && !$0.isComplete }
        guard let from = firstSource else { return XCTFail("开局不该全是空瓶") }

        // 找一支能接的瓶子
        let targets = viewModel.board.indices.filter { viewModel.board.canPour(from: from, to: $0) }
        guard let to = targets.first else { return XCTFail("开局应该至少有一个合法动作") }

        let before = viewModel.board.snapshot()
        viewModel.tap(from)
        viewModel.tap(to)

        XCTAssertEqual(viewModel.moveCount, 1)
        XCTAssertNotEqual(viewModel.board.snapshot(), before)

        viewModel.undo()
        XCTAssertEqual(viewModel.moveCount, 0)
        XCTAssertEqual(viewModel.board.snapshot(), before)
    }

    // MARK: - 出题与求解

    func testGeneratedLevelsAreSolvable() {
        let generator = LevelGenerator()
        for level in 1...12 {
            let config = LevelConfig.forLevel(level)
            let board = generator.makeBoard(config: config)
            XCTAssertFalse(board.isSolved, "第 \(level) 关不该开局就是完成态")
            XCTAssertTrue(board.bottles.allSatisfy { !$0.isComplete }, "第 \(level) 关开局不该有整瓶完成")
            XCTAssertNotNil(PuzzleSolver.solve(board), "第 \(level) 关必须可解")
        }
    }

    func testSolverSolvesHandMadeBoard() {
        let board = PuzzleBoard(bottles: [
            Bottle(id: 0, colors: [0, 1, 0, 1]),
            Bottle(id: 1, colors: [1, 0, 1, 0]),
            Bottle(id: 2, colors: []),
            Bottle(id: 3, colors: [])
        ])
        guard let solution = PuzzleSolver.solve(board) else {
            return XCTFail("这副牌是可解的")
        }

        var replay = board
        for move in solution.moves {
            XCTAssertNotNil(replay.pour(from: move.from, to: move.to))
        }
        XCTAssertTrue(replay.isSolved, "按解法重放应当通关")
    }

    func testHintIsALegalMove() {
        let generator = LevelGenerator()
        let board = generator.makeBoard(level: 4)
        guard let hint = PuzzleSolver.hint(board) else { return XCTFail("应当能给出提示") }
        XCTAssertTrue(board.canPour(from: hint.from, to: hint.to))
    }

    func testConfigCurve() {
        XCTAssertEqual(LevelConfig.forLevel(1).colors, 3)
        XCTAssertEqual(LevelConfig.forLevel(3).colors, 4)
        XCTAssertEqual(LevelConfig.forLevel(21).colors, min(13, Palette.all.count))
        XCTAssertEqual(LevelConfig.forLevel(1).empties, 2)
    }

    // MARK: - 点击语义

    @MainActor
    func testTapUnreachableTargetKeepsSelection() {
        // 0 号顶部红、1 号顶部橙（且整瓶同色，倒不进空瓶，自己也无处可去）
        let board = PuzzleBoard(bottles: [
            Bottle(id: 0, colors: [1, 1, 0]),
            Bottle(id: 1, colors: [1]),
            Bottle(id: 2, colors: [])
        ])
        let viewModel = GameViewModel(board: board, animatesPours: false)

        viewModel.tap(0)
        XCTAssertEqual(viewModel.selected, 0)

        viewModel.tap(1)  // 颜色不符、1 号自己也动不了
        XCTAssertEqual(viewModel.selected, 0, "倒不过去时不该把选中抢走")
        XCTAssertEqual(viewModel.rejection?.bottle, 1, "应当给出拒绝反馈")
        XCTAssertEqual(viewModel.moveCount, 0)
    }

    @MainActor
    func testTapOnPickableBottleSwitchesSelection() {
        let board = PuzzleBoard(bottles: [
            Bottle(id: 0, colors: [1, 0]),
            Bottle(id: 1, colors: [2, 3]),   // 顶部 3 能倒进空瓶，可以当新起点
            Bottle(id: 2, colors: [])
        ])
        let viewModel = GameViewModel(board: board, animatesPours: false)

        viewModel.tap(0)
        viewModel.tap(1)
        XCTAssertEqual(viewModel.selected, 1, "这一瓶能当新起点时才换选中")
    }

    @MainActor
    func testTapEmptyBottleSelectsNothing() {
        let viewModel = GameViewModel(startLevel: 1, animatesPours: false)
        let empty = viewModel.board.indices.first { viewModel.board[$0].isEmpty }
        guard let empty else { return XCTFail("第 1 关应当有空瓶") }

        viewModel.tap(empty)
        XCTAssertNil(viewModel.selected, "空瓶不能当起点")
    }

    @MainActor
    func testTapSameBottleTwiceDeselects() {
        let viewModel = GameViewModel(startLevel: 1, animatesPours: false)
        guard let source = viewModel.board.bottles.firstIndex(where: { !$0.isEmpty && !$0.isComplete }) else {
            return XCTFail("开局不该全是空瓶")
        }
        viewModel.tap(source)
        viewModel.tap(source)
        XCTAssertNil(viewModel.selected)
    }

    // MARK: - 倒水动画时序

    @MainActor
    func testInputUnlocksDuringSettling() async {
        let viewModel = GameViewModel(startLevel: 1)
        guard let from = viewModel.board.bottles.firstIndex(where: { !$0.isEmpty && !$0.isComplete }),
              let to = viewModel.board.indices.first(where: { viewModel.board.canPour(from: from, to: $0) }) else {
            return XCTFail("开局应当至少有一个合法动作")
        }

        viewModel.tap(from)
        viewModel.tap(to)
        XCTAssertTrue(viewModel.isInputLocked, "抬起/倒水阶段应当锁输入")

        // 0.72s 之后棋盘已落定，回正阶段不该再吞点击。
        // 这里不能写死 sleep：并发跑测试时调度延迟能到 100ms 以上，
        // 固定 0.85s 会卡在临界点上偶发失败，改成轮询。
        let deadline = Date().addingTimeInterval(2.0)
        while viewModel.isInputLocked && Date() < deadline {
            try? await Task.sleep(nanoseconds: 20_000_000)
        }
        XCTAssertFalse(viewModel.isInputLocked, "回正阶段应当已经解锁")

        let another = viewModel.board.bottles.firstIndex {
            !$0.isEmpty && !$0.isComplete && $0.id != from && $0.id != to
        }
        if let another {
            viewModel.tap(another)
            XCTAssertEqual(viewModel.selected, another, "回正阶段的点击不该被丢掉")
        }
    }

    @MainActor
    func testPourAnimationLocksInputThenApplies() async {
        let viewModel = GameViewModel(startLevel: 1)
        guard let from = viewModel.board.bottles.firstIndex(where: { !$0.isEmpty && !$0.isComplete }),
              let to = viewModel.board.indices.first(where: { viewModel.board.canPour(from: from, to: $0) }) else {
            return XCTFail("开局应当至少有一个合法动作")
        }

        let before = viewModel.board.snapshot()
        viewModel.tap(from)
        viewModel.tap(to)

        XCTAssertNotNil(viewModel.activePour, "倒水动画应当开始")
        XCTAssertEqual(viewModel.moveCount, 0, "动画期间不该记步")
        XCTAssertFalse(viewModel.canUndo, "动画期间不该允许撤销")
        XCTAssertEqual(viewModel.board.snapshot(), before, "动画期间棋盘状态还没落定")

        try? await Task.sleep(nanoseconds: 1_300_000_000)

        XCTAssertNil(viewModel.activePour, "动画应当结束")
        XCTAssertEqual(viewModel.moveCount, 1)
        XCTAssertTrue(viewModel.canUndo)
        XCTAssertNotEqual(viewModel.board.snapshot(), before)
        XCTAssertTrue(viewModel.board[to].colors.last == viewModel.board[to].topColor)
    }

    @MainActor
    func testTapIgnoredWhileAnimating() async {
        let viewModel = GameViewModel(startLevel: 1)
        guard let from = viewModel.board.bottles.firstIndex(where: { !$0.isEmpty && !$0.isComplete }),
              let to = viewModel.board.indices.first(where: { viewModel.board.canPour(from: from, to: $0) }) else {
            return XCTFail("开局应当至少有一个合法动作")
        }

        viewModel.tap(from)
        viewModel.tap(to)
        XCTAssertNotNil(viewModel.activePour)

        // 动画期间点别的瓶子，不应该改变选中态
        let other = viewModel.board.indices.first { $0 != from && $0 != to && !viewModel.board[$0].isEmpty }
        if let other {
            viewModel.tap(other)
            XCTAssertNil(viewModel.selected, "动画期间点击应当被忽略")
        }
    }
    // MARK: - 选关与进度

    func testSameLevelAlwaysDealsTheSameBoard() {
        let a = LevelGenerator().makeBoard(level: 7)
        let b = LevelGenerator().makeBoard(level: 7)
        XCTAssertEqual(a.snapshot(), b.snapshot(), "同一关必须永远是同一副牌，回关重打才有意义")
    }

    func testDifferentLevelsDealDifferentBoards() {
        let a = LevelGenerator().makeBoard(level: 5)
        let b = LevelGenerator().makeBoard(level: 6)
        XCTAssertNotEqual(a.snapshot(), b.snapshot())
    }

    @MainActor
    func testEnteringALevelDoesNotUnlockIt() {
        let viewModel = GameViewModel(board: PuzzleBoard(bottles: [
            Bottle(id: 0, colors: [0, 0, 0]),
            Bottle(id: 1, colors: [0]),
            Bottle(id: 2, colors: []),
            Bottle(id: 3, colors: [])
        ]), level: 3, animatesPours: false)

        let unlockedBefore = viewModel.bestLevel
        viewModel.start(level: 1)
        XCTAssertEqual(viewModel.bestLevel, unlockedBefore, "只是进关不该推进解锁进度")
        XCTAssertEqual(viewModel.solvedLevel, 2, "回到旧关不改通关记录")
    }

    @MainActor
    func testClearingALevelUnlocksTheNext() {
        let viewModel = GameViewModel(board: PuzzleBoard(bottles: [
            Bottle(id: 0, colors: [0, 0, 0]),
            Bottle(id: 1, colors: [0]),
            Bottle(id: 2, colors: []),
            Bottle(id: 3, colors: [])
        ]), level: 3, animatesPours: false)

        viewModel.tap(1)
        viewModel.tap(0)
        XCTAssertTrue(viewModel.isSolved)
        XCTAssertEqual(viewModel.solvedLevel, 3)
        XCTAssertEqual(viewModel.bestLevel, 4, "过关后第 4 关应当解锁")

        // 同一关再通关一次，进度不重复推进
        viewModel.restart()
        viewModel.tap(1)
        viewModel.tap(0)
        XCTAssertTrue(viewModel.isSolved)
        XCTAssertEqual(viewModel.bestLevel, 4)
        XCTAssertEqual(viewModel.solvedLevel, 3)
    }
}

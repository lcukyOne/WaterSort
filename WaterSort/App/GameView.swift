//
//  GameView.swift
//  WaterSort
//

import SwiftUI

struct GameView: View {
    @StateObject private var viewModel = GameViewModel()
    @State private var showsLevelPicker = false

    init() {
        #if DEBUG
        // 截图/核对用：`-showpicker` 直接把选关面板打开。
        _showsLevelPicker = State(initialValue: ProcessInfo.processInfo.arguments.contains("-showpicker"))
        #endif
    }

    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()

            VStack(spacing: 8) {
                header

                BoardView(
                    board: viewModel.board,
                    selected: viewModel.selected,
                    hint: viewModel.hint,
                    pour: viewModel.activePour,
                    rejection: viewModel.rejection,
                    onTap: { viewModel.tap($0) }
                )
                .padding(.horizontal, 16)
                .frame(maxHeight: .infinity)

                ControlBar(
                    canUndo: viewModel.canUndo,
                    isThinking: viewModel.isThinking,
                    onUndo: viewModel.undo,
                    onRestart: viewModel.restart,
                    onHint: { viewModel.requestHint() }
                )
                .padding(.horizontal, 20)
                .padding(.bottom, 6)
            }
            .padding(.top, 6)

            if showsLevelPicker {
                LevelPickerView(
                    unlocked: viewModel.bestLevel,
                    solved: viewModel.solvedLevel,
                    current: viewModel.level,
                    onSelect: { level in
                        showsLevelPicker = false
                        Haptics.select()
                        viewModel.start(level: level)
                    },
                    onClose: { showsLevelPicker = false }
                )
                .transition(.opacity)
                .zIndex(5)
            }

            if viewModel.isSolved {
                WinOverlay(
                    level: viewModel.level,
                    moves: viewModel.moveCount,
                    onNext: { viewModel.nextLevel() },
                    onReplay: { viewModel.restart() }
                )
                .transition(.opacity.combined(with: .scale(scale: 0.92)))
            }
        }
        .animation(.spring(response: 0.35, dampingFraction: 0.85), value: viewModel.isSolved)
        .animation(.easeOut(duration: 0.16), value: showsLevelPicker)
        .preferredColorScheme(.dark)
        .statusBarHidden(false)
        .onAppear { debugAutoPourIfNeeded() }
    }

    /// 调试倒水动画：`-autopour` 启动后自动走一步，可配合 `-pourSpeed 4` 放慢。
    private func debugAutoPourIfNeeded() {
        #if DEBUG
        guard ProcessInfo.processInfo.arguments.contains("-autopour") else { return }
        NSLog("[autopour] scheduled")
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { [weak viewModel] in
            NSLog("[autopour] firing")
            viewModel?.debugAutoPour()
        }
        #endif
    }

    private var header: some View {
        HStack(alignment: .center) {
            Button {
                showsLevelPicker = true
                Haptics.tap()
            } label: {
                HStack(spacing: 7) {
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 5) {
                            Text("第 \(viewModel.level) 关")
                                .font(.system(size: 22, weight: .bold, design: .rounded))
                            Image(systemName: "chevron.down")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundStyle(.white.opacity(0.35))
                                .offset(y: -2)
                        }
                        Text("\(LevelConfig.forLevel(viewModel.level).colors) 种颜色 · \(viewModel.board.count) 支试管")
                            .font(.system(size: 12))
                            .foregroundStyle(.white.opacity(0.55))
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Spacer()

            VStack(alignment: .trailing, spacing: 3) {
                Text("\(viewModel.moveCount)")
                    .font(.system(size: 22, weight: .bold, design: .rounded))
                    .monospacedDigit()
                Text("步数")
                    .font(.system(size: 12))
                    .foregroundStyle(.white.opacity(0.55))
            }
        }
        .padding(.horizontal, 22)
        .padding(.top, 4)
    }
}

#Preview {
    GameView()
}
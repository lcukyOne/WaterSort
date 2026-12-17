//
//  LevelPickerView.swift
//  WaterSort
//
//  选关面板。只列出已解锁的关，点哪个回哪个；通关的打勾，当前关高亮。
//  用自绘 overlay 而不是 sheet：iOS 15 没有 presentationDetents，
//  sheet 会整屏盖住，风格也和游戏里的深色卡片不搭。
//

import SwiftUI

struct LevelPickerView: View {
    /// 已解锁的最大关
    let unlocked: Int
    /// 已通关的最大关
    let solved: Int
    /// 当前正在玩的关
    let current: Int

    let onSelect: (Int) -> Void
    let onClose: () -> Void

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 10), count: 5)
    private let accent = Color(red: 0.36, green: 0.58, blue: 1.0)

    var body: some View {
        ZStack {
            Color.black.opacity(0.62)
                .ignoresSafeArea()
                .onTapGesture(perform: onClose)

            VStack(spacing: 16) {
                header

                ScrollView {
                    LazyVGrid(columns: columns, spacing: 10) {
                        ForEach(1...max(unlocked, 1), id: \.self) { level in
                            cell(level)
                        }
                    }
                    .padding(.vertical, 2)
                }
                .frame(height: min(gridHeight, 340))

                Text("过关自动解锁下一关")
                    .font(.system(size: 11))
                    .foregroundStyle(.white.opacity(0.35))
            }
            .padding(.horizontal, 18)
            .padding(.top, 18)
            .padding(.bottom, 14)
            .background(
                RoundedRectangle(cornerRadius: 26, style: .continuous)
                    .fill(Color(red: 0.09, green: 0.11, blue: 0.18))
                    .shadow(color: .black.opacity(0.35), radius: 24, y: 10)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 26, style: .continuous)
                    .strokeBorder(Theme.hairline, lineWidth: 1)
            )
            .padding(.horizontal, 24)
        }
    }

    /// ScrollView 不会自己缩到内容高度，13 关时会撑出一大片空白。
    /// 行数自己算：每行 50pt，行间距 10pt，超过 6 行（30 关）才开始滚动。
    private var gridHeight: CGFloat {
        let rows = (max(unlocked, 1) + columns.count - 1) / columns.count
        return CGFloat(rows) * 50 + CGFloat(max(0, rows - 1)) * 10 + 4
    }

    private var header: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 3) {
                Text("选择关卡")
                    .font(.system(size: 20, weight: .bold, design: .rounded))
                Text("已通关 \(solved) 关 · 解锁到第 \(unlocked) 关")
                    .font(.system(size: 12))
                    .foregroundStyle(.white.opacity(0.55))
            }

            Spacer()

            Button(action: onClose) {
                Image(systemName: "xmark")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(.white.opacity(0.6))
                    .frame(width: 30, height: 30)
                    .background(Theme.card, in: Circle())
            }
            .buttonStyle(.plain)
        }
    }

    private func cell(_ level: Int) -> some View {
        let isCurrent = level == current
        let isCleared = level <= solved

        return Button {
            onSelect(level)
        } label: {
            ZStack {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(isCurrent ? accent.opacity(0.22) : Theme.card)

                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(isCurrent ? accent : Theme.hairline,
                                  lineWidth: isCurrent ? 1.6 : 1)

                VStack(spacing: 1) {
                    Text("\(level)")
                        .font(.system(size: 17,
                                      weight: isCurrent ? .bold : .medium,
                                      design: .rounded))
                        .foregroundStyle(isCurrent ? Color.white : Color.white.opacity(0.85))

                    if isCleared {
                        Image(systemName: "checkmark")
                            .font(.system(size: 8, weight: .bold))
                            .foregroundStyle(Color.green.opacity(0.85))
                    }
                }
            }
            .frame(height: 50)
            .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(.plain)
    }
}

#Preview {
    ZStack {
        Theme.background.ignoresSafeArea()
        LevelPickerView(unlocked: 13, solved: 11, current: 12,
                        onSelect: { _ in }, onClose: {})
    }
    .preferredColorScheme(.dark)
}
//
//  ControlBar.swift
//  WaterSort
//

import SwiftUI

struct ControlBar: View {
    let canUndo: Bool
    let isThinking: Bool
    let onUndo: () -> Void
    let onRestart: () -> Void
    let onHint: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            ActionButton(title: "撤销", systemImage: "arrow.uturn.backward",
                         enabled: canUndo, action: onUndo)
            ActionButton(title: "重来", systemImage: "arrow.clockwise",
                         enabled: true, action: onRestart)
            ActionButton(title: isThinking ? "计算中" : "提示",
                         systemImage: isThinking ? "hourglass" : "lightbulb",
                         enabled: !isThinking, action: onHint)
        }
    }
}

struct ActionButton: View {
    let title: String
    let systemImage: String
    let enabled: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: systemImage)
                    .font(.system(size: 15, weight: .semibold))
                Text(title)
                    .font(.system(size: 15, weight: .semibold))
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            .background(Theme.card, in: Capsule())
            .overlay(Capsule().strokeBorder(Theme.hairline, lineWidth: 1))
            .foregroundStyle(enabled ? Color.white : Color.white.opacity(0.3))
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
    }
}
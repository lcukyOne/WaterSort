//
//  WinOverlay.swift
//  WaterSort
//

import SwiftUI

struct WinOverlay: View {
    let level: Int
    let moves: Int
    let onNext: () -> Void
    let onReplay: () -> Void

    /// 弹一下的图标。`symbolEffect` 是 iOS 17 才有的，低版本就静态显示。
    @ViewBuilder
    private func bounced<V: View>(_ view: V) -> some View {
        if #available(iOS 17.0, *) {
            view.symbolEffect(.bounce, value: level)
        } else {
            view
        }
    }

    var body: some View {
        ZStack {
            Color.black.opacity(0.55).ignoresSafeArea()
                .onTapGesture { }

            VStack(spacing: 16) {
                bounced(Image(systemName: "checkmark.seal.fill")
                    .font(.system(size: 48))
                    .foregroundStyle(.green))

                Text("第 \(level) 关完成")
                    .font(.title2.bold())

                Text("用了 \(moves) 步")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)

                VStack(spacing: 10) {
                    Button(action: onNext) {
                        Text("下一关")
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 13)
                            .background(Color.white, in: Capsule())
                            .foregroundStyle(Color.black)
                    }
                    .buttonStyle(.plain)

                    Button(action: onReplay) {
                        Text("再来一次")
                            .font(.subheadline.weight(.medium))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 11)
                            .background(Theme.card, in: Capsule())
                            .overlay(Capsule().strokeBorder(Theme.hairline, lineWidth: 1))
                            .foregroundStyle(.white)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.top, 4)
            }
            .padding(24)
            .frame(maxWidth: 320)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 26, style: .continuous)
                    .strokeBorder(Theme.hairline, lineWidth: 1)
            )
            .padding(.horizontal, 32)
        }
    }
}
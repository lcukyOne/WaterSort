//
//  Theme.swift
//  WaterSort
//
//  配色与视觉常量。颜色只在这里定义，方便统一换肤。
//

import SwiftUI

/// 一种“液体颜色”。用色相生成，避免手写 12 个 Color 常量。
struct LiquidColor: Identifiable, Hashable, Sendable {
    let id: Int
    let name: String
    let hue: Double

    var color: Color { Color(hue: hue, saturation: 0.68, brightness: 0.95) }
    var deep: Color { Color(hue: hue, saturation: 0.82, brightness: 0.62) }
    /// 圆柱体的高光带（比本体更亮、更淡），用来画“液体是立体的”那一下。
    var light: Color { Color(hue: hue, saturation: 0.45, brightness: 1.0) }
    /// 层口椭圆的暗边
    var shade: Color { Color(hue: hue, saturation: 0.86, brightness: 0.52) }

    var gradient: LinearGradient {
        LinearGradient(colors: [color, deep], startPoint: .top, endPoint: .bottom)
    }
}

enum Palette {
    /// 色相刻意拉开，保证相邻颜色在小尺寸下也能分辨。
    static let all: [LiquidColor] = [
        LiquidColor(id: 0, name: "红", hue: 0.00),
        LiquidColor(id: 1, name: "橙", hue: 0.07),
        LiquidColor(id: 2, name: "黄", hue: 0.13),
        LiquidColor(id: 3, name: "青柠", hue: 0.21),
        LiquidColor(id: 4, name: "绿", hue: 0.33),
        LiquidColor(id: 5, name: "薄荷", hue: 0.44),
        LiquidColor(id: 6, name: "青", hue: 0.50),
        LiquidColor(id: 7, name: "天蓝", hue: 0.56),
        LiquidColor(id: 8, name: "蓝", hue: 0.64),
        LiquidColor(id: 9, name: "紫", hue: 0.74),
        LiquidColor(id: 10, name: "品红", hue: 0.86),
        LiquidColor(id: 11, name: "粉", hue: 0.95)
    ]

    static func color(_ index: Int) -> LiquidColor {
        all[max(0, min(index, all.count - 1))]
    }
}

enum Theme {
    static let tubeWidthRatio: CGFloat = 0.30          // 试管宽高比
    static let liquidInset: CGFloat = 4                // 液体与玻璃壁的间距
    static let boardHSpacing: CGFloat = 10
    static let boardVSpacing: CGFloat = 16
    static let maxTubeHeight: CGFloat = 232
    static let maxTubeWidth: CGFloat = 74

    static let background = LinearGradient(
        colors: [
            Color(red: 0.05, green: 0.07, blue: 0.13),
            Color(red: 0.09, green: 0.12, blue: 0.22),
            Color(red: 0.04, green: 0.06, blue: 0.11)
        ],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

    static let card = Color.white.opacity(0.07)
    static let hairline = Color.white.opacity(0.12)
}

/// 试管的玻璃外形：底部圆角大，顶部接近平口。
struct TubeShape: Shape {
    var bottomRadius: CGFloat = 22
    var topRadius: CGFloat = 7

    // 手写四角不同的圆角矩形。iOS 16 的 UnevenRoundedRectangle 更好用，
    // 但这里要兼容 iOS 15，就用三段贝塞尔曲线自己画。
    func path(in rect: CGRect) -> Path {
        let tl = min(topRadius, rect.width / 2)
        let tr = min(topRadius, rect.width / 2)
        let bl = min(bottomRadius, rect.width / 2, rect.height / 2)
        let br = min(bottomRadius, rect.width / 2, rect.height / 2)
        let k: CGFloat = 0.5523

        var path = Path()
        // 左上
        path.move(to: CGPoint(x: rect.minX, y: rect.minY + tl))
        path.addCurve(
            to: CGPoint(x: rect.minX + tl, y: rect.minY),
            control1: CGPoint(x: rect.minX, y: rect.minY + tl * (1 - k)),
            control2: CGPoint(x: rect.minX + tl * (1 - k), y: rect.minY)
        )
        // 上边
        path.addLine(to: CGPoint(x: rect.maxX - tr, y: rect.minY))
        // 右上
        path.addCurve(
            to: CGPoint(x: rect.maxX, y: rect.minY + tr),
            control1: CGPoint(x: rect.maxX - tr * (1 - k), y: rect.minY),
            control2: CGPoint(x: rect.maxX, y: rect.minY + tr * (1 - k))
        )
        // 右边
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - br))
        // 右下
        path.addCurve(
            to: CGPoint(x: rect.maxX - br, y: rect.maxY),
            control1: CGPoint(x: rect.maxX, y: rect.maxY - br * (1 - k)),
            control2: CGPoint(x: rect.maxX - br * (1 - k), y: rect.maxY)
        )
        // 下边
        path.addLine(to: CGPoint(x: rect.minX + bl, y: rect.maxY))
        // 左下
        path.addCurve(
            to: CGPoint(x: rect.minX, y: rect.maxY - bl),
            control1: CGPoint(x: rect.minX + bl * (1 - k), y: rect.maxY),
            control2: CGPoint(x: rect.minX, y: rect.maxY - bl * (1 - k))
        )
        path.closeSubpath()
        return path
    }
}
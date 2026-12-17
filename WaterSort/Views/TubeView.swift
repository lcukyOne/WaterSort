//
//  TubeView.swift
//  WaterSort
//
//  一支试管：玻璃 + 分层液体 + 选中/提示状态。
//
//  画法参考了商业水排序小游戏的视觉语言（不是贴图，是程序化复刻）：
//  每一层液体当成一个“圆柱体”来画——横向从深到亮再到深的渐变造体积，
//  层顶压一个椭圆当“杯口”，层与层之间就自然形成弧形分界；
//  玻璃则是“暗底 + 内侧细描边 + 左右竖高光 + 管口椭圆 + 底部厚玻璃”。
//  这样不依赖任何位图，任意颜色、任意层数都能画。
//

import SwiftUI

struct TubeView: View {
    let bottle: Bottle
    /// 覆盖液面高度（单位：层，可为小数）。nil 表示按 colors.count 自动。
    var level: CGFloat? = nil
    var isSelected: Bool = false
    var isHintSource: Bool = false
    var isHintTarget: Bool = false
    /// 每次“点了但倒不了”加一，试管左右抖一下作为拒绝反馈。
    var shakeToken: Int = 0
    /// 整支试管当前的倾角（度，顺时针为正）。液体要用它反着转，水面才保持水平。
    var tilt: Double = 0

    private var cornerRadius: CGFloat { 22 }
    private var inset: CGFloat { Theme.liquidInset }

    private var resolvedLevel: CGFloat {
        let natural = CGFloat(bottle.colors.count)
        guard let level else { return natural }
        return min(max(level, 0), natural)
    }

    var body: some View {
        GeometryReader { geo in
            let innerWidth = max(geo.size.width - inset * 2, 1)
            let innerHeight = max(geo.size.height - inset * 2, 1)
            let unit = innerHeight / CGFloat(max(bottle.capacity, 1))
            let glass = TubeShape(bottomRadius: cornerRadius)

            ZStack {
                // 玻璃本身：一点点底透，让空管不是全黑的洞
                glass.fill(Color.white.opacity(0.04))

                // 液体
                LiquidColumn(
                    colors: bottle.colors,
                    capacity: bottle.capacity,
                    level: resolvedLevel,
                    unit: unit,
                    width: innerWidth,
                    height: innerHeight,
                    tilt: tilt
                )
                .clipShape(TubeShape(bottomRadius: cornerRadius - inset, topRadius: 6))
                .padding(.bottom, inset)
                .animation(.easeInOut(duration: 0.42), value: resolvedLevel)
                .animation(.spring(response: 0.34, dampingFraction: 0.72), value: tilt)

                // 玻璃的光泽层压在液体上面
                GlassOverlay(size: geo.size, cornerRadius: cornerRadius, isSelected: isSelected)
            }
            .clipShape(glass)
            .overlay {
                if isHintSource {
                    glass.stroke(Color.white.opacity(0.85), style: StrokeStyle(lineWidth: 2, dash: [5, 4]))
                        .shadow(color: .white.opacity(0.35), radius: 6)
                }
                if isHintTarget {
                    glass.stroke(Color.green.opacity(0.9), style: StrokeStyle(lineWidth: 2, dash: [5, 4]))
                        .shadow(color: .green.opacity(0.4), radius: 6)
                }
            }
            .shadow(color: .black.opacity(isSelected ? 0.45 : 0.25),
                    radius: isSelected ? 14 : 6,
                    y: isSelected ? 10 : 4)
            .scaleEffect(isSelected ? 1.04 : 1.0, anchor: .bottom)
            .offset(y: isSelected ? -12 : 0)
            .animation(.spring(response: 0.32, dampingFraction: 0.7), value: isSelected)
            .animation(.easeInOut(duration: 0.22), value: isHintSource)
            .animation(.easeInOut(duration: 0.22), value: isHintTarget)
        }
        .contentShape(Rectangle())
        .modifier(ShakeEffect(travel: CGFloat(shakeToken)))
        .animation(.linear(duration: 0.3), value: shakeToken)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
    }

    private var accessibilityText: String {
        if bottle.isEmpty { return "空试管" }
        let names = bottle.colors.map { Palette.color($0).name }.joined(separator: "、")
        return "试管，从底到顶：\(names)"
    }
}

// MARK: - 液体

/// 液体柱：每层是一个圆柱体，整体按液面高度裁切。
/// `level` 走进 animatableData，所以 4 层 → 1 层是连续下降的。
private struct LiquidColumn: View, Animatable {
    var colors: [Int]
    var capacity: Int
    var level: CGFloat
    var unit: CGFloat
    var width: CGFloat
    var height: CGFloat
    var tilt: Double = 0

    var animatableData: CGFloat {
        get { level }
        set { level = newValue }
    }

    /// 层与层交界那条弧的半高：细一点，只当分界线，别画成胶囊
    private var seamBulge: CGFloat { max(width * 0.055, 1.8) }
    /// 液面椭圆的半高：这个要明显，是“水面”本身
    private var surfaceBulge: CGFloat { max(width * 0.14, 4) }

    var body: some View {
        let surface = max(0, min(height, level * unit))
        let topColor = Palette.color(colors.last ?? 0)
        // 水面在世界坐标里是水平的，所以它在瓶身坐标里有一条斜率：
        // 瓶子顺时针转 θ，局部水面的 dy/dx 就是 -tanθ。
        let degrees = min(abs(tilt), 60)
        let slope = tan(degrees * .pi / 180) * (tilt >= 0 ? 1 : -1)
        let centerY = height - surface

        return ZStack(alignment: .bottom) {
            // 从底往上画：上层后画，压住下层顶面椭圆的后沿，
            // 交界处自然露出一条弧——这是“杯中杯”的关键。
            ForEach(Array(colors.enumerated()), id: \.offset) { index, color in
                LiquidBand(
                    hue: Palette.color(color),
                    width: width,
                    unit: unit,
                    bulge: seamBulge
                )
                .frame(width: width, height: unit + seamBulge, alignment: .bottom)
                .offset(y: -CGFloat(index) * unit)
            }

            // 顶层颜色再往上续一段：倾斜时液面高的一侧靠它填满，不然会露出空管
            if let last = colors.last {
                LiquidBand(
                    hue: Palette.color(last),
                    width: width,
                    unit: unit,
                    bulge: seamBulge
                )
                .frame(width: width, height: unit + seamBulge, alignment: .bottom)
                .offset(y: -CGFloat(colors.count) * unit)
            }
        }
        .frame(width: width, height: height, alignment: .bottom)
        // 液面不用“整根水柱转过去”——那样两侧会脱离管壁。
        // 水柱始终贴着管壁，只把上边界切斜，才是液体的样子。
        .clipShape(LiquidLevelClip(centerY: centerY, slope: slope))
        .overlay(alignment: .top) {
            if surface > 1 {
                SurfaceEllipse(hue: topColor, bulge: surfaceBulge)
                    .frame(width: width, height: surfaceBulge * 2)
                    .rotationEffect(.degrees(-tilt))
                    .offset(y: centerY - surfaceBulge)
            }
        }
    }
}

/// 液体上边界：一条斜率可变的斜线，左边贴壁、右边贴壁，底下一直到底。
/// `centerY` / `slope` 进 animatableData，倾斜和液面升降都能连续插值。
private struct LiquidLevelClip: Shape {
    var centerY: CGFloat
    var slope: CGFloat

    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { AnimatablePair(centerY, slope) }
        set {
            centerY = newValue.first
            slope = newValue.second
        }
    }

    func path(in rect: CGRect) -> Path {
        let dx = slope * rect.width / 2
        let leftY = min(max(centerY + dx, rect.minY), rect.maxY)
        let rightY = min(max(centerY - dx, rect.minY), rect.maxY)

        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: leftY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rightY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}

/// 一层液体 = 柱身 + 顶面椭圆。
/// 柱身底部是一条下凸的弧，顶面是一个完整椭圆；上层压在它上面，
/// 只露出椭圆的前沿，于是层与层之间就成了一条带厚度的弧线。
private struct LiquidBand: View {
    let hue: LiquidColor
    let width: CGFloat
    let unit: CGFloat
    let bulge: CGFloat

    private var side: LinearGradient {
        LinearGradient(
            stops: [
                .init(color: hue.deep.opacity(0.90), location: 0.0),
                .init(color: hue.color, location: 0.14),
                .init(color: hue.light, location: 0.34),
                .init(color: hue.color, location: 0.62),
                .init(color: hue.deep, location: 1.0)
            ],
            startPoint: .leading,
            endPoint: .trailing
        )
    }

    var body: some View {
        ZStack(alignment: .top) {
            // 柱身：直筒 + 底部下凸
            BandBody(bulge: bulge)
                .fill(side)
                // 弧口内侧留一点暗，接缝才沉得下去
                .overlay(alignment: .bottom) {
                    Ellipse()
                        .fill(hue.shade.opacity(0.26))
                        .frame(width: width, height: bulge * 2.4)
                        .blur(radius: 1.4)
                        .offset(y: bulge * 0.2)
                }

            // 顶面：一个完整椭圆，被上层压掉后沿
            Ellipse()
                .fill(
                    LinearGradient(
                        colors: [hue.light, hue.color, hue.shade.opacity(0.92)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .frame(width: width, height: bulge * 2)
                .overlay {
                    Ellipse()
                        .stroke(Color.white.opacity(0.12), lineWidth: 0.8)
                }
                .offset(y: -bulge)
        }
        .frame(width: width, height: unit + bulge, alignment: .top)
    }
}

/// 层底那条弧线：两端贴在层底，中间下凸一点点。
private struct SeamArc: Shape {
    let bulge: CGFloat

    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.maxY - bulge * 2))
        path.addQuadCurve(
            to: CGPoint(x: rect.maxX, y: rect.maxY - bulge * 2),
            control: CGPoint(x: rect.midX, y: rect.maxY + bulge * 2)
        )
        return path
    }
}

/// 柱身：上方是直筒，底部用一条下凸的二次曲线收口。
private struct BandBody: Shape {
    let bulge: CGFloat

    func path(in rect: CGRect) -> Path {
        var path = Path()
        let lip = rect.maxY - bulge
        path.move(to: CGPoint(x: rect.minX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: lip))
        path.addQuadCurve(
            to: CGPoint(x: rect.minX, y: lip),
            control: CGPoint(x: rect.midX, y: rect.maxY + bulge)
        )
        path.closeSubpath()
        return path
    }
}

/// 液面：一圈椭圆 + 内侧亮边 + 一点高光。
private struct SurfaceEllipse: View {
    let hue: LiquidColor
    let bulge: CGFloat

    var body: some View {
        ZStack {
            Ellipse()
                .fill(
                    LinearGradient(
                        colors: [hue.light, hue.color],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
            Ellipse()
                .stroke(Color.white.opacity(0.55), lineWidth: 1.2)
            Ellipse()
                .inset(by: bulge * 0.40)
                .fill(Color.white.opacity(0.20))
                .frame(height: bulge * 0.8)
                .offset(y: -bulge * 0.12)
        }
        .compositingGroup()
    }
}

// MARK: - 玻璃

/// 玻璃的光泽：内侧细描边、左右竖高光、管口椭圆、底部厚玻璃。
private struct GlassOverlay: View {
    let size: CGSize
    let cornerRadius: CGFloat
    let isSelected: Bool

    var body: some View {
        let shape = TubeShape(bottomRadius: cornerRadius)
        let w = size.width
        let h = size.height

        ZStack {
            // 内侧一圈柔光：玻璃有厚度
            shape
                .stroke(Color.white.opacity(0.13), lineWidth: 6)
                .blur(radius: 3)

            // 外沿描边
            shape
                .stroke(Color.white.opacity(isSelected ? 0.85 : 0.44),
                        lineWidth: isSelected ? 2.4 : 1.4)

            // 左高光条
            Capsule()
                .fill(
                    LinearGradient(
                        colors: [Color.white.opacity(0.01), Color.white.opacity(0.14), Color.white.opacity(0.02)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .frame(width: max(w * 0.055, 2), height: h * 0.66)
                .offset(x: -w * 0.27, y: -h * 0.04)

            // 右高光条（细一点，避免死板对称）
            Capsule()
                .fill(Color.white.opacity(0.07))
                .frame(width: max(w * 0.028, 1.5), height: h * 0.48)
                .offset(x: w * 0.31, y: h * 0.02)

            // 管口：一个压扁的椭圆，让管子看起来是开口的
            Ellipse()
                .fill(Color.white.opacity(0.05))
                .overlay(Ellipse().stroke(Color.white.opacity(0.26), lineWidth: 1.1))
                .frame(width: w * 0.82, height: max(w * 0.22, 6))
                .offset(y: -h * 0.5 + max(w * 0.11, 3))

            // 底部厚玻璃
            Ellipse()
                .fill(Color.white.opacity(0.07))
                .frame(width: w * 0.78, height: max(w * 0.20, 6))
                .offset(y: h * 0.5 - max(w * 0.14, 4))
        }
        .allowsHitTesting(false)
    }
}

/// 拒绝反馈：token 每加一就左右晃一下（幅度随周期衰减）。
private struct ShakeEffect: GeometryEffect {
    var travel: CGFloat

    var animatableData: CGFloat {
        get { travel }
        set { travel = newValue }
    }

    func effectValue(size: CGSize) -> ProjectionTransform {
        let phase = travel.truncatingRemainder(dividingBy: 1)
        let dx = sin(phase * .pi * 3) * 5 / (1 + phase * 1.5)
        return ProjectionTransform(CGAffineTransform(translationX: dx, y: 0))
    }
}

#Preview {
    HStack(spacing: 12) {
        TubeView(bottle: Bottle(id: 0, colors: [0, 4, 8, 2]))
        TubeView(bottle: Bottle(id: 1, colors: [3, 3]))
        TubeView(bottle: Bottle(id: 2, colors: [9, 9, 9, 9]), isSelected: true)
        TubeView(bottle: Bottle(id: 3, colors: []), isHintTarget: true)
    }
    .frame(height: 200)
    .padding()
    .background(Theme.background)
}
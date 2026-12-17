//
//  BoardView.swift
//  WaterSort
//
//  布局 + 倒水运镜。
//  倒水时源试管绕瓶底旋转并抬起，瓶口保持高于目标瓶口；一条带重力弧度的水柱从瓶口连到对方瓶口。
//
//  注意：试管的坐标是"算"出来的，不是用 GeometryReader 量的。
//  GeometryReader 读的是渲染后的 frame，一旦试管被旋转，读到的就是旋转包围盒（宽 70 → 176），
//  偏移会随之算飞。布局参数既然自己算，就顺手把每个槽位的 frame 一起算出来。
//

import SwiftUI

struct BoardView: View {
    /// 源管的真实 frame（由 GeometryReader 量出来，不是 layout 算的）。
    /// layout 期望的尺寸/位置和 SwiftUI 真正布局出来的对不上，差几十点，
    /// 水柱照着 layout 画就永远对不到管口。
    @State private var measuredSource: CGRect = .zero

    /// 源管"被拎起来"的进度：0 = 还在原位，1 = 完全到位。
    /// overlay 那支是在倒水开始那一帧才插进来的，如果直接把 position 写成终值，
    /// 它会是"啪"一下出现在倾斜的最远处——点击那一瞬间的闪跳就是这么来的。
    @State private var liftAmount: CGFloat = 0

    private static let boardSpace = "watersort.board"

    let board: PuzzleBoard
    let selected: Int?
    let hint: Move?
    let pour: ActivePour?
    var rejection: GameViewModel.Rejection? = nil
    let onTap: (Int) -> Void

    var body: some View {
        GeometryReader { geo in
            let layout = BoardLayout.make(bottles: displayBottles, in: geo.size)
            let motion = self.motion(layout, sourceRect: measuredSource == .zero ? nil : measuredSource)

            ZStack(alignment: .topLeading) {
                VStack(spacing: layout.vSpacing) {
                    ForEach(layout.rows.indices, id: \.self) { rowIndex in
                        HStack(spacing: layout.hSpacing) {
                            ForEach(layout.rows[rowIndex]) { bottle in
                                tubeView(bottle, layout: layout, motion: motion)
                            }
                        }
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                // 倒水中的源管单独画一层，用绝对位置落位。
                // 之前把它留在 VStack 里靠 .offset 位移：跨行往上倒时瓶口抬不到目标
                // 落点之上（水柱只有十几个点，甚至反向往上画），而且 offset 在
                // 旋转 anchor 叠加后位置对不上。独立层可以精确控制"瓶口正好高过落点"。
                if let motion, let pour, liftAmount > 0.001,
                   let sourceFrame = layout.frames[pour.source],
                   let sourceBottle = displayBottles.first(where: { $0.id == pour.source }) {
                    TubeView(
                        bottle: sourceBottle,
                        level: levelOverride(pour.source),
                        isSelected: false,
                        isHintSource: false,
                        isHintTarget: false,
                        shakeToken: 0,
                        tilt: motion.angle
                    )
                    .frame(width: layout.tubeSize.width, height: layout.tubeSize.height)
                    // 倾角和位移分前后两段：前半程先"飞出去"（还不歪），
                    // 后半程才"倒下来"。合成一段同时做的话，管子会在自己原位
                    // 歪着叠出一道暗色空玻璃的影，就是那层残影。
                    .rotationEffect(
                        .degrees(motion.angle * Double(max(0, liftAmount * 2 - 1))),
                        anchor: .bottom
                    )
                    // 用 .position 而不是 .offset：offset 在这个层叠里没生效过
                    // （跨行那帧源管根本没抬起来），position 是绝对落位，可靠。
                    .position(x: sourceFrame.midX + motion.offset.width * liftAmount,
                              y: sourceFrame.midY + motion.offset.height * liftAmount)
                    .animation(.spring(response: 0.34, dampingFraction: 0.72), value: pour.phase)
                    .zIndex(12)

                    if showPourCalibration {
                        // 白点 = overlay 源管的底部中心（rotation anchor）；
                        // 黄点在 Canvas 里画同一个 lip，两者本该重合。
                        Circle()
                            .fill(Color(red: 1, green: 0, blue: 1))
                            .frame(width: 7, height: 7)
                            .position(x: sourceFrame.midX + motion.offset.width,
                                      y: sourceFrame.maxY + motion.offset.height)
                            .zIndex(40)
                    }
                }

                if pour?.phase == .pouring, let motion, liftAmount > 0.9 {
                    // 水柱画在所有试管之上：倾斜的管子会盖住“瓶口正下方”那段，
                    // 压在下面就只能看到瓶口一小截，看起来像水柱断了。
                    stream(motion, color: pour?.move.color ?? 0)
                        // 尺寸必须是"棋盘本身"，不能是 10×10（Canvas 的 ideal size），
                        // 也不能用 .infinity（跟着 ZStack 走，容易和 layout 坐标错开）。
                        .frame(width: geo.size.width, height: geo.size.height, alignment: .topLeading)
                        .transition(.opacity)
                        .zIndex(20)
                }
            }
            // 明确定尺寸：ZStack 的尺寸如果不等于 geo，水柱 Canvas 的原点就和
            // layout 坐标错开，画出来的水柱会整根飘到管口上方去。
            .frame(width: geo.size.width, height: geo.size.height, alignment: .topLeading)
            .coordinateSpace(name: Self.boardSpace)
            .onChange(of: pour?.phase) { phase in
                if phase == .tilting {
                    liftAmount = 0
                    DispatchQueue.main.async {
                        withAnimation(.spring(response: 0.40, dampingFraction: 0.82)) {
                            liftAmount = 1
                        }
                    }
                } else if phase == .settling {
                    // 落回原位，和抬起用同一条弹簧，观感才连贯
                    withAnimation(.spring(response: 0.32, dampingFraction: 0.86)) {
                        liftAmount = 0
                    }
                } else if phase == nil {
                    liftAmount = 0
                }
            }
            .onPreferenceChange(SourceFrameKey.self) { rect in
                // 只在静止时采样。倒水途中源管被隐藏、布局在动，这时候更新会让
                // motion 重算、position 在动画中途跳一下（看起来就是"顿一下"）。
                guard pour == nil else { return }
                if rect != .zero, rect != measuredSource { measuredSource = rect }
            }
            .animation(.easeInOut(duration: 0.15), value: pour?.phase)
        }
    }

    // MARK: - 单支试管

    @ViewBuilder
    private func tubeView(_ bottle: Bottle, layout: BoardLayout, motion: Motion?) -> some View {
        let isSource = pour?.source == bottle.id
        let isInvolved = pour == nil || bottle.id == pour?.source || bottle.id == pour?.target

        // 倒水时源管改由 overlay 那一层画，这里必须"整块不渲染"而不是 opacity 0：
        // 用 opacity 0 的话外层那个 spring 会把它淡出 0.34 秒，这 0.34 秒里
        // overlay 的那支已经抬起来在飞了，两支同时可见 —— 就是那层残影。
        // 条件渲染是硬切，切换在同一帧完成，位置又完全重合，看不出来。
        Group {
            if !(isSource && liftAmount > 0.001) {
                TubeView(
                    bottle: bottle,
                    level: levelOverride(bottle.id),
                    isSelected: selected == bottle.id,
                    isHintSource: hint?.from == bottle.id,
                    isHintTarget: hint?.to == bottle.id,
                    shakeToken: rejection?.bottle == bottle.id ? (rejection?.token ?? 0) : 0,
                    tilt: 0
                )
            }
        }
        .frame(width: layout.tubeSize.width, height: layout.tubeSize.height)
        .opacity(isInvolved ? 1 : 0.22)
        .animation(.easeInOut(duration: 0.2), value: isInvolved)
        .zIndex(isSource ? 10 : 0)
        .background(
            GeometryReader { proxy in
                Color.clear.preference(
                    key: SourceFrameKey.self,
                    value: isSource ? proxy.frame(in: .named(Self.boardSpace)) : .zero
                )
            }
        )
        .onTapGesture { onTap(bottle.id) }
        .animation(.spring(response: 0.34, dampingFraction: 0.72), value: pour?.phase)
    }

    private var showPourCalibration: Bool {
        ProcessInfo.processInfo.arguments.contains("-pourlog")
    }

    // MARK: - 倒水运镜

    private struct Motion {
        let angle: Double
        let offset: CGSize
        let lip: CGPoint
        let mouth: CGPoint
    }

    private func motion(_ layout: BoardLayout, sourceRect: CGRect?) -> Motion? {
        guard let pour,
              let source = sourceRect ?? layout.frames[pour.source],
              let target = layout.frames[pour.target] else { return nil }

        let direction: Double = target.midX >= source.midX ? 1 : -1
        let isCrossRow = abs(target.midY - source.midY) > source.height * 0.5
        let gap = abs(target.midX - source.midX)
        // 倾角跟着"要跨多远"走：绕瓶底旋转时，瓶口会往倾斜方向甩出 w/2·cos + h·sin，
        // 倾角越大甩得越远。按目标距离反解倾角，瓶口才能自然落在目标正上方，
        // 不用靠横向平移硬拽（那样容易被屏幕边界卡住，水柱只剩一小截）。
        // 倾角是解出来的，不能随手调大：源试管绕瓶底旋转，瓶口横向甩出
        //   w/2·cosθ + h·sinθ
        // 相邻两支的中心距通常只有 1.5 个管宽，θ 一过 25° 甩出量就超过间距，
        // 瓶口会越过目标跑到它右边；而源管贴着屏幕左缘时又没有回拉空间，
        // 水柱只能横着穿过画面。所以这里按"甩出量 = 间距"反解，
        // 上限放到 32°（间距足够时能更斜），跨行给 24°。
        var body = 24.0
        if isCrossRow {
            body = 22
        } else {
            let needed = Double((gap - source.width / 2) / source.height)
            let solved = asin(min(max(needed, -1), 1)) * 180 / .pi
            body = min(max(solved, 14), 32)
        }
        let angle = body * direction
        let radians = angle * .pi / 180
        let cosT = CGFloat(cos(radians))
        let sinT = CGFloat(sin(radians))

        // 液体真正流出的点是倾斜侧的那个瓶口外角，不是顶部中点：
        // 绕瓶底旋转后，右上角（顺时针）/ 左上角（逆时针）就是最低的沿口。
        let corner = CGPoint(x: CGFloat(direction) * source.width / 2, y: -source.height)
        let rotated = CGPoint(
            x: corner.x * cosT - corner.y * sinT,
            y: corner.x * sinT + corner.y * cosT
        )
        let rawLip = CGPoint(x: source.midX + rotated.x, y: source.maxY + rotated.y)

        // 落点放到瓶口以下 0.26 管深：水柱伸进瓶子里，才像"落进液体"，
        // 而且在瓶口处不会被硬切断。
        let mouth = CGPoint(x: target.midX, y: target.minY + 34)

        // 竖直：瓶口必须高过落点，否则水柱要么短成一团、要么反向往上画
        // （从第二排往第一排倒就是这个情况：落点在 205，瓶口却在 359）。
        // 按"瓶口高出落点 gapY"反解位移，再用两条边界夹住：不顶出屏幕、水柱不过长。
        // 同排时目标瓶口本来就在源管口旁边，管子只要轻轻抬一点、把口子让到瓶口上方
        // 三四十点就行；给 96 会把它整支顶到棋盘顶部去，白白拉出一根长水柱。
        // 跨行才是真的要把管子从下一排拎到上一排，那时才需要大落差。
        let gapY: CGFloat = isCrossRow ? 86 : 70
        var dy = mouth.y - gapY - rawLip.y
        dy = min(dy, 0)                              // 只抬不压
        dy = max(dy, mouth.y - 170 - rawLip.y)       // 水柱不超过 260pt
        dy = max(dy, -(source.minY + 4))             // 别把管顶推出屏幕

        // 水平：把瓶口挪到目标落点附近，但整支管子的包围盒不能出屏
        let boxW = source.width * cosT + source.height * abs(sinT)
        let minDX = 4 + boxW / 2 - source.midX
        let maxDX = layout.size.width - 4 - boxW / 2 - source.midX
        var dx = mouth.x - rawLip.x
        if minDX < maxDX {
            dx = min(max(dx, minDX), maxDX)
        }

        let lip = CGPoint(x: rawLip.x + dx, y: rawLip.y + dy)
        if ProcessInfo.processInfo.arguments.contains("-pourlog") {
            NSLog("[pourlog] angle=%.1f dir=%.0f src=(%.1f,%.1f) w=%.1f h=%.1f rawLip=(%.1f,%.1f) dx=%.1f dy=%.1f lip=(%.1f,%.1f) mouth=(%.1f,%.1f) tgtMidX=%.1f",
                  angle, direction, source.midX, source.midY, source.width, source.height,
                  rawLip.x, rawLip.y, dx, dy, lip.x, lip.y, mouth.x, mouth.y, target.midX)
        }
        return Motion(angle: angle, offset: CGSize(width: dx, height: dy), lip: lip, mouth: mouth)
    }

    @ViewBuilder
    private func stream(_ motion: Motion, color: Int) -> some View {
        PourStream(lip: motion.lip,
                   mouth: motion.mouth,
                   angle: motion.angle,
                   liquid: Palette.color(color))
    }

    // MARK: - 数据映射

    /// 倒水过程中，目标试管提前显示“倒完之后”的颜色，靠液面裁切把它慢慢露出来。
    private var displayBottles: [Bottle] {
        guard let pour, pour.phase != .tilting else { return board.bottles }
        return board.bottles.map { bottle in
            guard bottle.id == pour.target else { return bottle }
            return pour.after[pour.target]
        }
    }

    /// 倒水过程中临时覆盖液面高度（单位：层）。
    private func levelOverride(_ id: Int) -> CGFloat? {
        guard let pour, pour.phase == .pouring else { return nil }
        if id == pour.source { return CGFloat(pour.after[pour.source].colors.count) }
        if id == pour.target { return CGFloat(pour.after[pour.target].colors.count) }
        return nil
    }

    /// 4 支以内 3 列，8 支以内 4 列，再多用 5 列，并尽量均匀分行。
    static func splitIntoRows(_ bottles: [Bottle]) -> [[Bottle]] {
        guard !bottles.isEmpty else { return [] }
        let perRow = bottles.count <= 4 ? 3 : (bottles.count <= 8 ? 4 : 5)
        let rowCount = Int((Double(bottles.count) / Double(perRow)).rounded(.up))
        let base = bottles.count / rowCount
        let extra = bottles.count % rowCount

        var result: [[Bottle]] = []
        var cursor = 0
        for rowIndex in 0..<rowCount {
            let size = base + (rowIndex < extra ? 1 : 0)
            result.append(Array(bottles[cursor..<cursor + size]))
            cursor += size
        }
        return result
    }
}

// MARK: - 布局计算

private struct SourceFrameKey: PreferenceKey {
    static var defaultValue: CGRect = .zero
    static func reduce(value: inout CGRect, nextValue: () -> CGRect) {
        let next = nextValue()
        if next != .zero { value = next }
    }
}

struct BoardLayout {
    let size: CGSize
    let tubeSize: CGSize
    let rows: [[Bottle]]
    let frames: [Int: CGRect]
    let hSpacing: CGFloat
    let vSpacing: CGFloat

    static func make(bottles: [Bottle], in size: CGSize) -> BoardLayout {
        let rows = BoardView.splitIntoRows(bottles)
        let rowCount = max(rows.count, 1)
        let maxColumns = max(rows.map(\.count).max() ?? 1, 1)
        let hSpacing = Theme.boardHSpacing
        let vSpacing = Theme.boardVSpacing

        let heightPerRow = (size.height - vSpacing * CGFloat(rowCount - 1)) / CGFloat(rowCount)
        let widthPerColumn = (size.width - hSpacing * CGFloat(maxColumns - 1)) / CGFloat(maxColumns)
        let heightLimit = min(max(heightPerRow, 96), Theme.maxTubeHeight)
        let widthLimit = min(widthPerColumn, Theme.maxTubeWidth)
        let tubeWidth = min(heightLimit * Theme.tubeWidthRatio, widthLimit)
        let tubeHeight = tubeWidth / Theme.tubeWidthRatio
        let tubeSize = CGSize(width: tubeWidth, height: tubeHeight)

        let totalHeight = CGFloat(rowCount) * tubeHeight + CGFloat(rowCount - 1) * vSpacing
        let startY = (size.height - totalHeight) / 2

        var frames: [Int: CGRect] = [:]
        for (rowIndex, row) in rows.enumerated() {
            let rowWidth = CGFloat(row.count) * tubeWidth + CGFloat(row.count - 1) * hSpacing
            let startX = (size.width - rowWidth) / 2
            for (column, bottle) in row.enumerated() {
                frames[bottle.id] = CGRect(
                    x: startX + CGFloat(column) * (tubeWidth + hSpacing),
                    y: startY + CGFloat(rowIndex) * (tubeHeight + vSpacing),
                    width: tubeWidth,
                    height: tubeHeight
                )
            }
        }

        return BoardLayout(size: size, tubeSize: tubeSize, rows: rows, frames: frames,
                           hSpacing: hSpacing, vSpacing: vSpacing)
    }
}

// MARK: - 水柱

/// 倒水的水柱。
///
/// 不再用 `stroke`：描边沿着整条路径宽度恒定，画出来就是一根等径的棒子，
/// 这也是"水柱很僵硬"的真正原因。这里沿中心线采样，左右各偏 `w(t)/2`
/// 围成闭合面，宽度才能从瓶口的粗收到末端的细；再叠一层随时间推进的正弦扰动，
/// 水柱就在"流"，而不是冻在那一刻。
private struct PourStream: View {
    let lip: CGPoint
    let mouth: CGPoint
    let angle: Double
    let liquid: LiquidColor

    var body: some View {
        // 30fps + Canvas：Canvas 只跑一次绘制闭包，比一堆 Shape 每帧重建便宜得多，
        // 也终于有了明确的 size —— 早先用 Shape 铺满棋盘时坐标系不可控，
        // 水柱经常只画到瓶口一小截。
        TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { context in
            let now = context.date.timeIntervalSinceReferenceDate
            Canvas { ctx, size in
                Self.draw(into: &ctx, size: size, now: now,
                          lip: lip, mouth: mouth, angle: angle, liquid: liquid)
            }
        }
        .allowsHitTesting(false)
        .transaction { $0.disablesAnimations = true }
    }

    private static func draw(into ctx: inout GraphicsContext, size: CGSize,
                             now: Double, lip: CGPoint, mouth: CGPoint,
                             angle: Double, liquid: LiquidColor) {
        guard size.width > 1, size.height > 1 else { return }

        let phase = (now * 1.6).truncatingRemainder(dividingBy: 10)
        let drop = max(mouth.y - lip.y, 12)
        let lean = CGFloat(sin(angle * .pi / 180))

        // 中心线：出口先顺着倾角甩出一段"水舌"，中后段被重力拉直，最后垂直落进瓶口。
        // 起点压在管口沿口的下缘：水柱是画在玻璃之上的（否则会被倾斜的管身挡住），
        // 起点一旦高过沿口就会盖住管口那道椭圆轮廓，看着像水从玻璃外皮冒出来。
        // 水从沿口最低点被重力直接拽下去，方向是"竖直向下"，不是沿管轴——
        // 之前给了 lean 方向的初速，水柱就先斜出去再拐回来，成了个 S 形钩子。
        let p0 = CGPoint(x: lip.x, y: lip.y - 6.0)
        let p1 = CGPoint(x: p0.x + lean * 2.0, y: p0.y + drop * 0.34)
        let p2 = CGPoint(x: mouth.x, y: mouth.y - drop * 0.30)
        let p3 = mouth

        let steps = 30
        var centers: [CGPoint] = []
        centers.reserveCapacity(steps + 1)
        for i in 0...steps {
            let t = CGFloat(i) / CGFloat(steps)
            let m = 1 - t
            let a = m * m * m, b = 3 * m * m * t, c = 3 * m * t * t, d = t * t * t
            let x = p0.x * a + p1.x * b + p2.x * c + p3.x * d
            let y = p0.y * a + p1.y * b + p2.y * c + p3.y * d
            // 极小的横向摆动：完全笔直会读成一根塑料条
            let sway = 1.4 * sin(.pi * t * 2.2 + CGFloat(phase) * 0.7) * (1 - t * 0.6)
            centers.append(CGPoint(x: x + sway, y: y))
        }

        func halfWidth(_ t: CGFloat) -> CGFloat {
            // 瓶口最粗 → 被重力抽细 → 落点前再收一点，避免糊成色块
            let base: CGFloat
            // 管口最粗、被重力拉细，这是"水"和"塑料管"在形状上的关键差别
            // 单调收细：水刚离开管口时最粗（还带着管口那一截截面），越往下被重力
            // 拉得越细。之前做成"两头尖、中间鼓"的纺锤，像一根鱼刺。
            base = 9.0 + 2.6 * sin(.pi * t) - 1.0 * t
            let wobble = 1 + 0.10 * sin(2 * .pi * (t * 1.9 + CGFloat(phase) * 0.6))
            return max(base * wobble, 2) / 2
        }

        var left: [CGPoint] = []
        var right: [CGPoint] = []
        left.reserveCapacity(centers.count)
        right.reserveCapacity(centers.count)
        for i in centers.indices {
            let t = CGFloat(i) / CGFloat(max(centers.count - 1, 1))
            let prev = centers[max(i - 1, 0)]
            let next = centers[min(i + 1, centers.count - 1)]
            let dx = next.x - prev.x
            let dy = next.y - prev.y
            let len = max((dx * dx + dy * dy).squareRoot(), 0.0001)
            let nx = -dy / len
            let ny = dx / len
            let h = halfWidth(t)
            left.append(CGPoint(x: centers[i].x + nx * h, y: centers[i].y + ny * h))
            right.append(CGPoint(x: centers[i].x - nx * h, y: centers[i].y - ny * h))
        }

        var shape = Path()
        shape.move(to: left[0])
        for point in left.dropFirst() { shape.addLine(to: point) }
        for point in right.reversed() { shape.addLine(to: point) }
        shape.closeSubpath()

        // 柔光改成一层低透明度同形填充（Canvas 里做高斯模糊同样会拖慢）
        ctx.fill(shape, with: .color(liquid.color.opacity(0.08)))
        // 主体留一点透明度：完全实心的水柱看起来像一根塑料管
        ctx.fill(shape, with: .linearGradient(
            Gradient(colors: [liquid.deep.opacity(0.74), liquid.deep.opacity(0.52)]),
            startPoint: p0, endPoint: p3))

        // 内芯：一条比主体窄的水色带，做出"水柱中间是实心、边缘发虚"的层次
        let coreA = inset(0.30)
        let coreB = inset(0.68)
        var core = Path()
        core.move(to: coreA[0])
        for point in coreA.dropFirst() { core.addLine(to: point) }
        for point in coreB.reversed() { core.addLine(to: point) }
        core.closeSubpath()
        ctx.fill(core, with: .color(liquid.light.opacity(0.26)))

        // 边缘一条细亮线：水在深色背景上"透光"的感觉主要来自这道折射边
        ctx.stroke(shape, with: .color(liquid.light.opacity(0.30)), lineWidth: 0.9)

        if ProcessInfo.processInfo.arguments.contains("-pourlog") {
            ctx.fill(Path(ellipseIn: CGRect(x: lip.x - 4, y: lip.y - 4, width: 8, height: 8)),
                     with: .color(Color(red: 0, green: 1, blue: 1)))
        }

        // 起端圆头：平切口会露出一个方角，补一颗同宽的圆把断口收圆

        // 圆柱高光：沿左侧内缩一条窄带
        func inset(_ ratio: CGFloat) -> [CGPoint] {
            zip(left, right).map { a, b in
                CGPoint(x: a.x + (b.x - a.x) * ratio, y: a.y + (b.y - a.y) * ratio)
            }
        }
        let bandA = inset(0.20)
        let bandB = inset(0.42)
        var band = Path()
        band.move(to: bandA[0])
        for point in bandA.dropFirst() { band.addLine(to: point) }
        for point in bandB.reversed() { band.addLine(to: point) }
        band.closeSubpath()
        ctx.fill(band, with: .color(.white.opacity(0.20)))


        // 纵向流纹：三条随时间往下滚的暗纹，这是"看起来在流"最省力的办法
        let scroll = CGFloat((now * 0.55).truncatingRemainder(dividingBy: 1))
        for k in 0..<3 {
            let u = 0.28 + CGFloat(k) * 0.22
            let start = (scroll + CGFloat(k) / 3).truncatingRemainder(dividingBy: 1)
            let span: CGFloat = 0.30
            var line = Path()
            var began = false
            var s = start
            while s <= min(start + span, 1) {
                let idx = Int(s * CGFloat(centers.count - 1))
                let a = left[idx]
                let b = right[idx]
                let point = CGPoint(x: a.x + (b.x - a.x) * u, y: a.y + (b.y - a.y) * u)
                if began { line.addLine(to: point) } else { line.move(to: point); began = true }
                s += 0.02
            }
            var streaks = ctx
            streaks.opacity = 0.13
            streaks.stroke(line, with: .color(liquid.deep), lineWidth: 1.3)
        }

        // 落点：两圈涟漪 + 三颗错相位水珠
        for k in 0..<3 {
            let progress = ((now / 0.9) + Double(k) * 0.34).truncatingRemainder(dividingBy: 1)
            let r = 3.0 + CGFloat(progress) * 13
            var c = ctx
            c.opacity = 0.42 * (1 - progress)
            c.stroke(Path(ellipseIn: CGRect(x: mouth.x - r, y: mouth.y - r * 0.32,
                                            width: r * 2, height: r * 0.64)),
                     with: .color(liquid.light), lineWidth: 1.2)
        }
        // 落点正中的白色水花核心：水柱砸在液面上的那一小块高光
        ctx.fill(Path(ellipseIn: CGRect(x: mouth.x - 9, y: mouth.y - 3.2,
                                        width: 18, height: 6.4)),
                 with: .color(liquid.light.opacity(0.5)))
        let drops: [(CGFloat, Double, CGFloat)] = [(-8, 0, 3.0), (6, 0.35, 2.4), (-2, 0.68, 2.0)]
        for item in drops {
            let progress = ((now / 0.62) + item.1).truncatingRemainder(dividingBy: 1)
            let lift = -sin(progress * .pi) * 10
            let size = item.2
            var c = ctx
            c.opacity = 0.85 * (1 - progress * 0.8)
            c.fill(Path(ellipseIn: CGRect(x: mouth.x + item.0 + CGFloat(progress) * 3 - size / 2,
                                          y: mouth.y - 2 + CGFloat(lift) - size / 2,
                                          width: size, height: size)),
                   with: .color(liquid.light))
        }
    }
}

#Preview {
    let board = PuzzleBoard(bottles: [
        Bottle(id: 0, colors: [0, 1, 2, 3]),
        Bottle(id: 1, colors: [4, 5, 6, 7]),
        Bottle(id: 2, colors: [8, 9, 10, 11]),
        Bottle(id: 3, colors: [3, 2, 1, 0]),
        Bottle(id: 4, colors: [7, 6, 5, 4]),
        Bottle(id: 5, colors: [])
    ])
    return BoardView(board: board, selected: 1, hint: nil, pour: nil, onTap: { _ in })
        .padding()
        .background(Theme.background)
}
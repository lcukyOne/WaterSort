# WaterSort · 水排序

一个纯 SwiftUI 写的水排序（Water Sort Puzzle）小游戏。iOS 15+，零第三方依赖：玻璃杯和分层液体全部用 `Path` + 渐变实时绘制，整个工程没有一张位图。

<p align="center">
  <img src="docs/gameplay.jpg" width="230">
  <img src="docs/pour.jpg" width="180">
  <img src="docs/levels.jpg" width="230">
</p>

<p align="center"><sub>第 13 关 · 倒水动画 · 选关面板</sub></p>

- **能玩**：3 → 12 色的难度曲线，倒水三段式动画、撤销、重来、提示、选关、进度保存
- **不会出死局**：发牌前先跑一次 DFS 求解器验证可解，失败重洗，最后还有保底牌型兜底
- **同一关永远是同一道题**：关号当种子喂给洗牌，重打能比步数
- **24 个单元测试**：规则、截断、撤销、出题可解性、求解器、提示、点击语义、倒水动画时序与输入锁
- **开箱即跑**：`open WaterSort.xcodeproj`，选任意 iPhone 模拟器 ⌘R

> 这个工程里最花时间的是两件事，都单独写了：[液体和玻璃是怎么画的](#液体和玻璃是怎么画的)、[倒水动画怎么做出来的](#倒水动画怎么做出来的)。
## 运行

最低 iOS 15.0（为了能装到低系统设备上）。

1. 双击 `WaterSort.xcodeproj`
2. 选 `WaterSort` scheme，任意 iPhone 模拟器，⌘R

命令行验证：

```sh
xcodebuild build -project WaterSort.xcodeproj -scheme WaterSort \
  -destination 'platform=iOS Simulator,name=iPhone 18 Pro'

xcodebuild test -project WaterSort.xcodeproj -scheme WaterSort \
  -destination 'platform=iOS Simulator,name=iPhone 18 Pro'
```

24 个单元测试全部通过（规则、截断、撤销、出题可解性、求解器、提示、点击语义、倒水动画时序与输入锁）。


## 目录结构

```
WaterSort/
├── App/
│   ├── WaterSortApp.swift      入口
│   └── GameView.swift          主界面（头部信息 + 棋盘 + 操作栏 + 通关弹窗）
├── Models/
│   ├── Bottle.swift            一支试管：colors[0] 是最底层
│   ├── Move.swift              一次倒水记录
│   ├── ActivePour.swift        倒水动画上下文 + 三个阶段
│   ├── PuzzleBoard.swift       纯逻辑：canPour / pour / 快照 / 可行动作
│   └── LevelConfig.swift       难度曲线：每两关加一种颜色，3 → 12
├── Engine/
│   ├── PuzzleSolver.swift      DFS + 状态去重，求一步提示 / 验证可解
│   └── LevelGenerator.swift    随机均分 → 验证可解 → 发牌（带降级与保底）
├── Audio/
│   └── SoundEngine.swift       倒水读 water.wav（读不到退回合成）+ 通关琶音
├── Resources/
│   └── water.wav               倒水录音素材，1.05s 循环缓冲
├── ViewModels/
│   └── GameViewModel.swift     选瓶、倒水、撤销、提示、关卡推进、触觉、音效、动画时序
├── Views/
│   ├── BoardView.swift         自动分行、按可用空间缩放
│   ├── TubeView.swift          玻璃 + 分层液体 + 选中/提示状态
│   ├── ControlBar.swift        撤销 / 重来 / 提示
│   ├── LevelPickerView.swift   选关面板（自绘 overlay，兼容 iOS 15）
│   └── WinOverlay.swift        通关弹窗
└── Design/
    └── Theme.swift             配色（12 色，色相拉开）、尺寸、TubeShape
```


## 三条核心规则（`PuzzleBoard.canPour`）

- 目标瓶必须还有空位
- 目标瓶为空，或顶部颜色与源瓶顶部一致
- 源瓶不能是已完成状态（避免一失手毁掉整关）

另外加了两条“省步数”剪枝，同时能大幅减小求解器的搜索空间：

- 整瓶只有一种颜色却往空瓶倒 → 判非法
- 已装满的瓶子不能再倒出


## 出题为什么不会出死局

随机洗牌后不直接发牌，而是先跑一次求解器：

```
随机均分 → 排除开局就有整瓶完成 → 求解器验证可解 → 发牌
```

失败则重洗（最多 40 次），仍失败就降一种颜色重来；最后还有“每种颜色拆两瓶各 2 层”的保底牌型，保证永远可解。


## 液体和玻璃是怎么画的

没有任何位图，全部是 `Path` + 渐变，所以颜色和层数可以随便变：

- **每一层当成一个圆柱体**。柱身用横向渐变（深 → 亮 → 深）造出受光面，中间那道亮带固定在 34% 处，等于假设光源在左上。
- **层与层之间是一条弧，不是直线**。做法是每层都画一个完整的“顶面椭圆”和一个“底部下凸的柱身”，并且**从底往上叠**：上层后画，压住下层椭圆的后沿，只剩前沿露出来，交界处就成了一条带厚度的弧。这就是“杯中杯”的全部秘诀——之前直接画矩形 + 一条弧线，看起来永远像色块。
- **裁切会把顶层椭圆切掉**，所以液面另外补一个 `SurfaceEllipse`：椭圆水面 + 白色亮边 + 内侧高光。倒水时液面高度连续插值，这个水面就是“水位线”。
- **倾斜时水面必须水平**。最开始试的是“整根水柱按倾角反向转”，结果水柱两侧脱离了管壁，看起来像一根斜着悬在管里的棒子。正确做法是水柱始终贴壁，只把**上边界切一条斜线**——`LiquidLevelClip` 就是这么干的：`centerY` 是平均液面，`slope = tan(倾角)`，两者都放进 `animatableData`，倾斜和液面升降都能连续插值。斜率方向对得上：瓶子顺时针转 θ，水面在瓶身坐标里的 `dy/dx` 就是 `-tanθ`。
- **玻璃**是“暗底 + 内侧柔光描边 + 左右竖高光 + 管口椭圆 + 底部厚玻璃”。管口那个压扁的椭圆很关键，它让管子看起来是**开口**的，而不是一根封闭的柱子。


## 倒水动画怎么做出来的

一次倒水分三段，由 `GameViewModel.run(_:)` 驱动，`ActivePour.Phase` 是这个状态机的唯一真相：

| 阶段 | 时长 | 画面 |
| --- | --- | --- |
| `tilting` | 0.28s | 试管绕瓶底旋转、抬起，朝目标瓶口挪过去；无关试管压暗到 55% |
| `pouring` | 0.44s | 水柱从瓶口连到对方瓶口，源瓶液面回落、目标瓶液面上升（同时发生） |
| `settling` | 0.24s | 水柱消失、试管回正，**此时才把棋盘状态落定** |

三个实现要点：

1. **液面是连续插值的，不是一层一层跳。** `LiquidColumn` 用 `Animatable` 把 `level`（单位：层，可为小数）放进 `animatableData`，再用“可见高度”裁切整根液体柱。所以 4 层 → 1 层是平滑下降，上升同理。
2. **布局坐标是算出来的，不是量的。** 一开始用 `GeometryReader` + `PreferenceKey` 测每支试管的位置，结果试管一旋转，测到的 frame 变成旋转包围盒（宽 70 → 176），偏移当场算飞。现在由 `BoardLayout` 直接按行列算出每个槽位的 `CGRect`。
3. **出水点是瓶口的那个外角，不是顶部中点。** 试管倾斜后真正会溢出的是最低的沿口（顺时针→右上角，逆时针→左下角），从那里起笔水柱才自然。水柱用三次贝塞尔，前两个控制点先竖直、末段才收口，避免横穿管身。

倾角不是写死的：绕瓶底旋转时瓶口会甩出 `w/2·cos + h·sin` 这么远，所以按“源和目标差几条试管”反解倾角（10°–30°，跨行 15°），瓶口自然落在目标正上方，不用靠横向平移硬拽。水柱画在所有试管之上，倾斜的管身才不会把“瓶口正下方”那段挡掉。


### 倒水动画（2026-12-15 重做）

倒水时源管单独抬到一层 overlay 上，用 `.position` 落位（`.offset` 在 ZStack + `rotationEffect(anchor:.bottom)` 的层叠里不生效，源管压根不动）。

两个关键坑：

- **水柱被裁成指甲盖大**：Canvas / Shape 的 ideal size 只有 10×10，塞进 ZStack 又没给显式 `frame`，整根水柱被裁在一小块里。给 Canvas 和它所在的 ZStack 都写死 `geo.size` 才是对的。
- **布局坐标不可信**：按 `BoardLayout` 算出来的瓶位和 SwiftUI 实际排出来的能差四十多点，水柱起点永远对不上管口。现在用 `GeometryReader` + `PreferenceKey` 把源管真实 frame 量出来再参与运算。

几何规则：

- 同排：源管只轻抬 70pt，倾角按"瓶口甩出量 = 瓶间距"反解（实测可用区间 14–22°）。
- 跨行往上倒：源管要真的拎到目标瓶上方，按"管口高出落点 86pt"反解位移，并把管顶夹在屏幕内。
- 落点取 `target.minY + 34`，水柱从管口垂直落到目标瓶口，不再伸到瓶底。
- 源管压在别的瓶子上时加投影 + 一层淡暗底，无关瓶降到 `opacity 0.22`，焦点才读得清。

水柱本身用 `Canvas` + `TimelineView(.animation(minimumInterval: 1/30))` 画：中心线是竖直的三次贝塞尔（**不要**给沿管轴的初速，否则水柱先斜出去再拐回来，成 S 形钩子），宽度 `9.0 + 2.6·sin(πt) − 1.0·t` 单调收细，三层叠加（外晕 0.14 / 主体 deep 色 / 内芯 light 色）+ 边缘一条 0.9pt 亮线。


## 选关与进度

点左上角「第 N 关」打开选关面板：网格里是全部已解锁的关，打勾的是通关过的，带蓝框的是当前关，点一下直接切过去。

进度存两个键，不能混：

| 键 | 含义 | 什么时候变 |
| --- | --- | --- |
| `WaterSort.solvedLevel` | 最高通关关 | 真的通关那一刻 |
| `WaterSort.bestLevel` | 已解锁的最大关 | 通关后 `level + 1` |

分开存是因为「进关」和「过关」必须分开。早先的版本在 `start(level:)` 里一进关就把最高关往上推，接上选关之后就会出现「点进第 20 关就等于解锁第 20 关」——这关白送了。现在解锁只发生在 `markSolved()` 一处，在旧关重刷也不会把进度改乱。

**同一关永远是同一副牌。** 关号当种子（`SeededGenerator`，SplitMix64）喂给洗牌，折回第 5 关打的就是当初那道题。没有这个，选关就退化成「随机开一局」，重打也没法比步数。

老版本只存过 `bestLevel`，没有 `solvedLevel`。读取时把已解锁范围的前面都当成已通关（最后一关留空），这样老进度不会丢，也不会突然多出一堆没打过的关。

调试用启动参数（仅 DEBUG）：

```sh
# 自动走一步并放慢 6 倍，方便逐帧看
xcrun simctl launch <device> com.local.watersort -autopour YES -pourSpeed 6

# 固定牌型 + 把画面定格在“水正在流”的那一刻，用来看颜色对不对
xcrun simctl launch <device> com.local.watersort -demoboard YES -autopour YES -freezepour YES

# 直接开局到第 12 关，截图用
xcrun simctl launch <device> com.local.watersort -level 12

# 直接打开选关面板，截图用
xcrun simctl launch <device> com.local.watersort -level 13 -showpicker YES
```


## 音效

**倒水声是录音素材**，不再是合成的。

`Resources/water.wav`：从一段 1.78s 的倒水录音里裁出来的 1.05s（0.10s–1.15s）。前面 0.09s 是静音、后面 0.6s 是尾音，都不该进游戏。裁完转成 44.1kHz 单声道，归一化到峰值 0.60，首 30ms / 尾 60ms 各做淡化，这样 `.loops` 循环播放时接缝不会出咔哒。倒水动画只有 0.44s，所以实际播到的是"起音 → 中段"，正好是水刚流出来的那段，比任何合成音都对。

`SoundEngine.loadRecordedWater()` 从 bundle 读这个文件；读不到（或采样率/声道数不对）就退回合成版。合成版的三层结构留在代码里当兜底：

| 层 | 频段 | 作用 |
| --- | --- | --- |
| 低频水柱 | 0–300Hz，两级低通 | 厚度，也是"不刺耳"的关键 |
| 中频哗 | 320–1100Hz，两级低通相减 | 主体，占三成能量 |
| 气泡 | 380–1000Hz 的短正弦，间距 12–67ms 随机 | 韵律。每一颗都是"音高下滑 + 指数衰减" |

**为什么合成的水声永远差一口气**：第一版能量全堆在 1–2kHz（人耳最敏感区），所以又尖又吵，而且纯噪声没有节奏，只是"嘶"。把频谱重心压到 200–1000Hz、补上气泡韵律之后仍然只是"像水"，因为它始终是稳态噪声——真实的水流有无数个随机撞击、气泡、共振，耳朵一秒就能分辨。这一类声音别自己调参，直接找素材。

**通关**：C5-E5-G5-C6 四个音依次进入，每个带两三次谐波和指数衰减，最后一个拖长。这个仍是合成的，琶音本来就是合成器擅长的东西。

其他细节：

- 资源放在 synchronized folder 里，会自动平铺进 `.app` 根目录，所以 `Bundle.main.url(forResource: "water", withExtension: "wav")` 能直接命中（代码里还多试了 `Resources/`、`Audio/` 两个子目录写法，防着 Xcode 以后改行为）。
- 进出声都淡变（进 70ms / 出 90ms），循环 buffer 硬停会有"啪"。
- 音频会话用 `.ambient`：跟随静音开关，不打断用户正在听的歌；引擎起不来就静默降级。
- 音量靠数据定：倒水峰值 0.60、播放音量 0.45。

调试开关：`-soundsdump YES` 启动时把实际加载的 buffer 和 `chime.wav` 写进沙盒 Documents（用录音素材时只会导出 `water0.wav`，内容是那份录音），方便在电脑上量频谱；`-silent YES` 全程静音（测试进程自动静音）。


## 打包成 ipa（不签名，给巨魔 / TrollStore 用）

```bash
# 1. 归档（Release，设备架构，强制不签名）
xcodebuild archive \
  -project WaterSort.xcodeproj -scheme WaterSort -configuration Release \
  -destination 'generic/platform=iOS' \
  -archivePath /tmp/WaterSort.xcarchive \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY=""

# 2. 手工拼 Payload（不签名的 ipa 就是这个结构，别用 -exportArchive，那会强制签名）
mkdir -p /tmp/ipa/Payload
cp -R /tmp/WaterSort.xcarchive/Products/Applications/WaterSort.app /tmp/ipa/Payload/
cd /tmp/ipa && zip -qry -X WaterSort-1.0.ipa Payload
```

要点：

- `zip` 一定要带 `-X`，否则会把 macOS 的扩展属性（`._` 开头的文件）打进包里，巨魔安装会失败。
- 不签名是正常的，TrollStore 自己会用 ldid 签。`codesign -dv` 报 `code object is not signed at all` 就是对的。
- 图标必须在 `Assets.xcassets/AppIcon.appiconset` 里，actool 才会往 `Info.plist` 注入 `CFBundleIcons`，巨魔列表里才有图。


## 踩过的坑

**液体上下颠倒了。** `colors[0]` 是底层，但 `VStack` 是从上往下堆的，直接把 `colors` 顺序塞进去，整瓶液体就反了：屏幕上瓶底那层其实是逻辑上的顶层。表现是倒水时颜色对不上——点一瓶看着顶部是黄色，倒进空瓶的却是红色，而且源瓶看起来是“瓶底的水被抽走、上面的水整体往下掉”。修法只有一句 `Array(colors.reversed())`，顺手把液面高光从“贴着瓶底”挪到了液面位置。

**水柱只剩一小截。** 固定 26° 倾角下，瓶口会甩到目标外侧 40pt，靠横向平移去够，结果又被“别把管子挤出屏幕”的 clamp 拦住，瓶口停在目标斜上方 15pt 处——水柱短到像抖了一下。改成按距离反解倾角后，平移量基本是 0。

**点击顺手把选中抢走。** 原来点了一个倒不进去的目标瓶，会把它切成新的选中瓶，玩家想改目标得再点一次源瓶。现在只有“这一瓶自己还能当起点”时才换选中，否则保留选中并抖一下 + 一次硬触觉，明确告诉你这一下不成。


## 想继续加的东西

- **最少步数 / 星级评价**：把 `PuzzleSolver` 的 DFS 换成 A*，启发函数用“断色层数”（同一瓶内相邻两层颜色不同的次数），现在的 `score(_:_:)` 就是现成的排序入口。
- **液面晃动**：水平已经有了（`LiquidLevelClip`），再往上就是倾斜复位后液面晃两下再停——一条衰减正弦，加进 `animatableData` 就行，不用 SpriteKit。
- **每关最佳步数**：`solvedLevel` 只记了打通没打通，再加上每关的最少步数就能在选关面板里显示成绩。
- **每日挑战**：`SeededGenerator` 已经有了，把种子从关号换成「日期 + 难度」就能一天一题。


## 关于视觉参考

画风参照的是市面上常见的水排序小游戏（微信小游戏里那一类）。参照的只是「玻璃杯 + 分层液体」的风格方向，**仓库里没有任何第三方贴图，画面全部由代码绘制**：

- 这类游戏的液体颜色大多烘死在 PNG 像素里，而水排序每层颜色随机，位图根本没法复用；能复用的只有玻璃壳，而壳里通常已经画着液体，抠图成本比程序画更高。
- 第三方美术属于他人版权资产，打包进要发布的 App 有风险；程序化复刻「看起来像」的观感没有这个问题。


## 什么时候才需要 SpriteKit

现在这套是纯 SwiftUI 绘制，日常 60fps 没问题。真正需要 SpriteKit / Metal 的是这些：

- 液体要**晃动、晃动后回稳**（弹簧 + 波动方程），或倾倒时液面倾斜变形
- 两种液体**混合、渐变过渡**
- 大量**溅射粒子**、水面折射扭曲（iOS 17 起也可以先用 SwiftUI 的 `.layerEffect` + Metal shader 试，比上 SpriteKit 便宜）

水排序的玩法本身不需要这些，把“体积感 + 弧线 + 玻璃”画对，观感差距就补掉大半了。真要上 SpriteKit，现在的 `PuzzleBoard` / `PuzzleSolver` / `GameViewModel` 一行都不用动，只换渲染层。


## 关于参考项目

GitHub 上的水排序开源实现以 Flutter / JS / Go 居多，Swift 版本都很小。本工程是独立重写，没有复制任何现有代码；`tsybulin/ColorBottles`、`sidhant947/water-sort` 等是 GPL-3.0，直接抄会有许可证传染问题，只建议读思路。


## License

[MIT](LICENSE)。代码和 `water.wav` 都可以随便用，商用自行判断。

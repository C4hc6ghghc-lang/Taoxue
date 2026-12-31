# 涛学 2.8（57）验证

[构建记录](https://github.com/C4hc6ghghc-lang/Taoxue/actions/runs/52873630672) · [构建代码](https://github.com/C4hc6ghghc-lang/Taoxue/commit/acf76858edfdfd00fe574d4fc7f68ee9f7c274cc) · [简约书桌](docs/2.8/iPad-recent.png) · [笔记纸](docs/2.8/iPad-workspace-note.png)

- iPad 和 iPhone 模拟器从 2.7（50）覆盖升级，检查原书、PDF、偏好、PencilKit 笔迹和旧笔记。iPad 发布版实测书桌打开教材、点图钉打开和收起笔记、分栏与翻页条。
- 241 项核心检查通过。其中覆盖 192 组不同纸型、旧接纸方向与尺寸、折叠状态及缩放倍率。模拟器在 1216 页教材上检查笔记开合前后的页面尺寸、缩放值、滚动偏移和画布身份，以及相邻页和笔记撤销记录的独立性。
- 11 项导出检查通过。构建包未签名，应用标识为 <code>com.taoxue.study</code>。与 2.7 对比，Info.plist 仅版本号和构建号变化。模拟器结果不包含用户证书重签、真机覆盖或真实 Apple Pencil 手感。

| 文件 | 字节数 | SHA-256 |
| --- | ---: | --- |
| TX28.ipa | 22832635 | <code>cf8b3ce248d64e996b629fcd4f5b13b25d27f3d12713b6b30f53fa5fc15317f6</code> |
| TX28.zip | 10960407 | <code>99c2fb3580011da749639be0bf03357bfb81e606e16584c07fcb78b474071b71</code> |

# 涛学 2.7（50）验证

[构建记录](https://github.com/C4hc6ghghc-lang/Taoxue/actions/runs/52701076010) · [构建代码](https://github.com/C4hc6ghghc-lang/Taoxue/commit/3bcd88da85b99c4da9d3a712c07951ae4b39707d) · [界面实测](docs/2.7/TX27-guide.pdf)

- iPad 与 iPhone 模拟器从 2.6.1（46）原位升级，检查 PDF、图钉、最近书写位置、PencilKit 笔迹和收起的本页笔记。
- iPad 发布版检查四个入口和右上角控件的间距、按住与滑动、横屏侧栏内进入外观、返回、再次进入并关闭，以及「目录与书签」和「恢复适宽」的实际位置。另检查书桌、资料库、分栏、两侧翻页及返回。
- 243 项核心检查和 11 项导出检查通过。系统 26 的清透玻璃由 UIKit 和 SwiftUI 绘制。模拟器截图不能验证实体 iPad 的动态高光、触感、签名或耗电。
- 真机包未签名，应用标识保持 `com.taoxue.study`。与 2.6.1 对比，Info.plist 仅版本号和构建号变化。

| 文件 | 字节数 | SHA-256 |
| --- | ---: | --- |
| TX27.ipa | 22978491 | `b2ec6c63986dbdb5c51cd50ded34b17ed3501fdfc347ad634df11ddb3db440d9` |
| TX27.zip | 11024802 | `60e8944c0ec9a3eb7419e1b41313af255bfa2e9703350486bfac7af69c907434` |

# 涛学 2.6.1（46）验证

[构建记录](https://github.com/C4hc6ghghc-lang/Taoxue/actions/runs/52565522652) · [构建代码](https://github.com/C4hc6ghghc-lang/Taoxue/commit/80cea673eaa189e30800d3feb4aecf88aa951f2a)

- 在 iPad 和 iPhone 模拟器从 2.6（40）覆盖升级，检查 PDF、图钉、最近书写位置、PencilKit 笔迹和收起的本页笔记。
- 在两款模拟器切换原版与清透玻璃，检查页码、画布实例和撤销记录仍然保留。iPad 发布版测试按住「＋」再松开，检查插入菜单、双侧翻页条、分栏及导航。
- 240 项核心检查和 11 项导出检查通过。未在实体 iPad 验证动态反光、笔感、签名或耗电。
- 真机包未签名，应用标识保持 `com.taoxue.study`。与 2.6 对比，Info.plist 仅版本号和构建号变化。

| 文件 | 字节数 | SHA-256 |
| --- | ---: | --- |
| TX261.ipa | 22980661 | `723d128ef514ad1dc499248c7372996a90d4a5f07316715bb5f67850b84a0e69` |
| TX261.zip | 11028712 | `8e41381e50ee02ed4a8edf332474f56d5d431bcbcabda6dd8ee852d6d9f83ec2` |

# 涛学 2.6（40）验证

[运行记录](https://github.com/C4hc6ghghc-lang/Taoxue/actions/runs/52524620469) · [构建代码](https://github.com/C4hc6ghghc-lang/Taoxue/commit/fb544783e7755c0ef5febd114fb72d6f9d81cd87) · [图解](docs/2.6/TX26-guide.pdf)

- iPad 和 iPhone 模拟器从 2.5（37）原位升级，检查 PDF、图钉、最近书写位置、PencilKit 笔迹和已收起的本页笔记。
- iPad 发布版界面测试检查导航、首页设置、悬浮栏、纸张分栏及实际拖动两侧翻页条。
- 本地 240 项核心检查，另做 1,216 页存档升级、存取压力和笔迹回放。模拟器输出另做 11 项 PDF 和版面检查。
- 真机目标编译通过，应用标识仍为 `com.taoxue.study`，与 2.5 相比 Info.plist 仅版本号和构建号改变。未签名，未在实体设备测试闪签、笔感、玻璃动态效果或耗电。
- 已复核归档、CRC 和文件内容，备用 ZIP 中只有相同的 IPA。

| 文件 | 字节数 | SHA-256 |
| --- | ---: | --- |
| TX26.ipa | 22963787 | `e1bf72fb5d255adcf483ece91e0ddf0be08f53ce51785018f8e5a13dce731827` |
| TX26.zip | 11020130 | `593cf2fb98877191e928224014c62ad31f2bf51563348a55959b4e699221ef39` |

# 涛学 2.5（37）验证

[运行记录](https://github.com/C4hc6ghghc-lang/Taoxue/actions/runs/52474753368) · [构建代码](https://github.com/C4hc6ghghc-lang/Taoxue/commit/034baab5e556c066018e1b9fe2f779a2f904face) · [图解](docs/2.5/TX25-guide.pdf)

- iPad 和 iPhone 模拟器从 2.4（35）原位升级，检查 PDF、图钉、最近书写位置、PencilKit 笔迹和已收起的本页笔记。
- 接纸验证采用实际画布坐标，检查右半张、左整张与右双张的相邻纸边。iPad 上还检查草稿缩小、松手、交换两边、近写再还原，验证近写时资料缩放不变。
- [缩小草稿](docs/2.5/iPad-workspace-edge.png) · [双张接纸](docs/2.5/iPad-workspace-double.png) · [三栏](docs/2.5/iPad-workspace-triple.png) · [iPhone](docs/2.5/iPhone-17-workspace-floating.png)
- 另用 2.4 源码保存 1,216 页测试书，2.5 读取、保存并重开后，第 156 页、关联草稿和三份模拟笔迹数据一致。
- 本地核心检查 236 项，另有笔迹存取压力和回放检查，模拟器输出另做 11 项 PDF 和版面检查。
- 真机目标编译通过，应用标识仍为 `com.taoxue.study`，与 2.4 相比 Info.plist 仅版本号和构建号改变。未签名，未在实体设备测试闪签、笔感、玻璃动态效果或耗电。
- 已复核归档、CRC 和文件内容，备用 ZIP 中只有相同的 IPA。

| 文件 | 字节数 | SHA-256 |
| --- | ---: | --- |
| TX25.ipa | 23053595 | `9245db98b848d2d0c85eba9048af05ac6deab2cf3c6cb7610989cb9148be5eac` |
| TX25.zip | 11057636 | `99bccfa60c11fb38a84a4527bd0795e512639f32c5b3091bd2995924511ac2a1` |

# 涛学 2.4（35）验证

[下载与使用](README.md) · [运行记录](https://github.com/C4hc6ghghc-lang/Taoxue/actions/runs/52447419302) · [构建代码](https://github.com/C4hc6ghghc-lang/Taoxue/commit/a74297a0587005fdea1333737ad144a3ec71dc26) · [书写图解](docs/2.4/TX24-guide.pdf)

- Xcode 真机编译已通过，arm64 未签名。与 2.3（31）相比，包内 Info.plist 仅版本号和构建号变化。两版均使用 `com.taoxue.study`，最低系统 17.0。
- iPhone 与 iPad 模拟器将 2.3 覆盖至 2.4，核验 PDF、笔迹、图钉、折起的接纸和最近书写位置。验证分栏撤销、自动沉浸回调与画布身份。iPad 发布版界面测试实际点击悬浮开关、拖动手柄、进出沉浸并重新固定。自动沉浸的连续输入由测试代码触发。
- [固定栏](docs/2.4/iPad-workspace-tools.png) · [悬浮栏](docs/2.4/iPad-workspace-floating.png) · [沉浸](docs/2.4/iPad-workspace-immersive.png) · [分栏](docs/2.4/iPad-workspace-commands.png) · [手机](docs/2.4/iPhone-17-workspace-immersive.png)
- 11 项版面、笔迹和 PDF 输出检查通过。真机上的第三方笔触感、耗电、闪签签名和覆盖安装仍需实机确认。
- 安装包和备用 ZIP 通过解压、内容及文件校验。下载的备用包内只有一份与直接下载完全一致的 IPA。

| 文件 | 字节数 | SHA-256 |
| --- | ---: | --- |
| TX24.ipa | 23037379 | `d61d9bcab856652fd6becaa59cb2e3d10fdb66d81a1f19d4cdd78df77b678161` |
| TX24.zip | 11050876 | `7fa20239f1429c97d511efc516bec1bdd6526c21759230b9c98532c581991987` |

## 本地检查

- `bash ci/core.sh` 通过 234 项检查，含悬浮栏位置、窗口边界、常用笔、两栏比例以及停笔等待、取消和展开后的保护时间。
- `bash ci/core.sh --upgrade23` 用 2.3 源码写入本地目录，用当前源码读取，切换月白、保存并重新打开。1,216 页教材的第 156 页、折起的接纸、关联草稿和原配色保持一致。三份笔迹使用模拟字节，未调用 PencilKit。
- `bash ci/core.sh --stress` 处理 72 次写入替换和 288 次文件读回，无过期或临时文件残留。`bash ci/core.sh --replay` 通过 65,349 次笔迹数据核对，含 32 次中断和 23 次取消。

# 涛学 2.3（31）验证

[下载说明](README.md)　·　[一页图解](docs/2.3/TX23-guide.pdf)　·　[构建及验证](https://github.com/C4hc6ghghc-lang/Taoxue/actions/runs/52294184306)　·　[代码](https://github.com/C4hc6ghghc-lang/Taoxue/commit/d7742049cdadf8eaf769931cccfa41cd6ca6a99d)

- 在 iPhone 17 和 iPad Air 11 英寸 M3 模拟器上将 2.2（30）覆盖到 2.3。重读示例 PDF、图钉、笔迹、折起的接纸和最近书写位置。两个设备还验证了 1,216 页连续阅读、跨页批注和 315 MB 文件备份恢复。
- iPad 发布版界面测试打开教材、常用和完整书写工具、分栏、拖动并双击分隔线，打开功能面板，再从书桌打开草稿和笔记。通过滑动导航进入资料库，整理、阅读原件、续写、保存返回。
- 拖动中线时临时复用纸面图块，松手恢复屏幕密度。模拟器对同一画布连续提交 32 次页面内容不变的更新，均跳过重复配置，并保留画布和撤销记录。检查不代表真机续航、触感或温度实测。
- 本地和 macOS 通过 221 项核心检查。另有 11 项答题卡及导出检查。模拟存储测试覆盖 32 次中断、23 次取消和 65,349 次笔迹数据核对。
- 对比两版未签名 IPA 的 Info.plist，只有版本号和构建号改变。实际覆盖还需沿用相同的签名团队和应用标识。TX23.ipa 共 22,953,859 字节，SHA-256 为 <code>2df9e802818824f835383fca1725d97aaadc00a35d3d038f2f1c1a6804a3d05c</code>。

# 涛学 2.2（30）验证

[下载说明](README.md)　·　[构建及验证](https://github.com/C4hc6ghghc-lang/Taoxue/actions/runs/52256352770)　·　[代码](https://github.com/C4hc6ghghc-lang/Taoxue/commit/7b9f6286d85337d5a8eb66cfaaa53e487444d22c)

- iPhone 17 和 iPad Air 11 英寸 M3 模拟器从 2.1.1（29）覆盖到 2.2。核对合成样本内的 PDF、图钉、手写笔迹、折起的接纸，另测 1,216 页连续阅读和 315 MB 文件备份。
- 在第 157 页写入文字和笔迹，接纸后尝试用错误笔记 ID 删除。确认拒绝后用正确 ID 删除并重新读盘，核对第 156 页笔记和第 157 页的原始对象。
- 在宽屏 iPad 将草稿缩至适宽的 76%，检查其起点、手动平移、两次换边后的纸张位置和画布身份。
- iPad 发布版界面测试打开教材、展开及收起工具、打开草稿和笔记、滑动导航到资料库、整理、阅读原件、续写和保存返回。模拟器不能验证实体设备的触感、笔延迟及续航。
- 本地存储压力测试使用模拟数据交错写入并重读，完成 65,349 次笔迹内容检查，覆盖 32 次中断和 23 次取消。
- 本地及 macOS 执行 207 项核心检查，另对导出和答题卡执行 11 项检查。IPA 对比上版的应用配置仅修改版本和构建号。签名团队及实际应用标识仍须沿用原值。
- TX22.ipa 共 22,887,779 字节，SHA-256 为 <code>4558cc58f941911503df1afa6a86f4b351b84298359db34e740a54949c526d5f</code>。

# 涛学 2.1.1（29）验证

[下载与覆盖安装](README.md)　·　[构建及验证](https://github.com/C4hc6ghghc-lang/Taoxue/actions/runs/52246599219)　·　[源码](https://github.com/C4hc6ghghc-lang/Taoxue/commit/1b08ed7c8c61a464e76ac76a34415320f41dea1b)

- 2.1（27）崩溃日志报主线程 <code>Thread stack size exceeded</code>。匹配同一版本的 arm64 可执行文件，确认触发点在 Swift 解码含 <code>TrayPicker</code> 的工具栏类型时。拆分工具行、工具分类和按钮标签，移除编辑器中隐藏的导航栈。检查新旧真机版二进制，含该组件的最长 Swift 类型引用从 1,752 字节降至 286 字节。这个长度反映编译产物中的类型描述大小，不能换算成实际栈占用。新版 LC_MAIN 主线程栈配置为 4 MiB。资料格式不变。
- 将简约布局的导航恢复到 2.0 所用的竖排四项和窄屏底栏。移除系统侧栏切换。编辑器按层隔离弹窗，打开前核对最新本子和当前页，避免重复打开。资料整理的行内操作共用一个背景。
- iPhone 17 和 iPad Air 11 英寸 M3 模拟器均执行从 2.1（27）到 2.1.1 的覆盖测试，核对 PDF、图钉、笔迹和折起的笔记，另测 1,216 页批注和约 315 MB 的资料备份恢复。
- [iPad 界面测试](Tests/OpeningTests.swift)在准备好测试资料后，启动 Release 配置的应用并通过 XCUITest 点击界面，验证书桌最近教材、草稿、笔记本、资料整理与收起、原件阅读、续写以及保存返回。入口测试沿用常规启动路径。还检查了教材内「功能」面板的展开和收起。测试使用合成样本，未在报告故障的实体 iPad 上验证。
- 本地和 macOS 运行 201 项核心检查，另在本地核对 PDF 输出、笔迹和五科答题卡。两个 IPA 的 Info.plist 对比仅版本与构建号不同。下载分支解压后内容与交付 IPA 一致。真机覆盖仍要求签名团队和实际应用标识一致。
- TX211.ipa 共 22,854,085 字节，SHA-256 为 <code>14082003c33d16f2013bf80e6e6a1e1c0375633548fe709d4bd5ce6dccb5b30e</code>。

# 涛学 2.1（27）验证

[操作指南](docs/2.1/TX21-guide.pdf)　·　[构建与检查](https://github.com/C4hc6ghghc-lang/Taoxue/actions/runs/52210761157)　·　[源代码](https://github.com/C4hc6ghghc-lang/Taoxue/commit/7e0657a9481a6b2f8dd395d51bcc553105931296)

| 模拟器 | 书桌 | 拖纸速度 | 批注工具 |
| --- | --- | --- | --- |
| iPhone 17 | [晴海](docs/2.1/iPhone-17-sea.png) | [调速](docs/2.1/iPhone-17-panel-speed.png) | [紧凑布局](docs/2.1/iPhone-17-workspace-tools.png) |
| iPad Air 11 英寸 M3 | [晴海](docs/2.1/iPad-sea.png) | [调速](docs/2.1/iPad-panel-speed.png) | [分栏布局](docs/2.1/iPad-workspace-tint.png) |

## 操作与设计

- 对照 Apple 的[标签栏](https://developer.apple.com/design/human-interface-guidelines/tab-bars)、[工具栏](https://developer.apple.com/design/human-interface-guidelines/toolbars)和[滑块](https://developer.apple.com/design/human-interface-guidelines/sliders)指南，使用 SwiftUI 的系统导航、分段选择器、滑块及步进器。调速预设带选中语义和至少 44 点高的触控区域，辅助功能大字号下分两列。书写工具保留中文名称和精简模式。
- 拖动时按屏幕点计算手指增量，边界截断后从当前纸面位置继续。遇到捏合时结束本次倍率计算，惯性仍由系统负责。内容偏移更新时跳过同步重入的重复绘制。
- 本地和 macOS 各通过 201 项核心检查。测试 23 档各 200 次连续位移，另测起手、重复回调、小纸居中、越界和反向回拖。另测旧版速度键、已有值优先、偏好丢失、损坏副本和首次使用。另测 5,832 个实色背景上的标签配色，并检查手机和平板四种主题的「新建」按钮截图。未用手指在真机上测量。

## 数据与安装

- 两款模拟器先安装以 2.0（23）源码编译的调试版，写入 3.25 倍偏好、PDF、图钉、笔迹和收起的页边笔记。覆盖安装 2.1 后，检查旧内容和最近打开的本子。本轮两台模拟器均未取到旧速度，均启用了 6 倍。2.0 没有独立的速度副本，系统缺失该项时默认 6 倍。另在 2.1 测试库写入 4.75 倍副本，清掉速度偏好，多次重新启动后核对已恢复。
- 复测 1,216 页连续批注、跨页查找、分栏、导出、整库备份与约 315 MB 合成资料恢复。另用 ci/check_print.py 核对中文文本、笔迹、长笔记续页及五科答题卡。
- 与 2.0 的 36 项 Info.plist 字段逐一比对，只有版本和构建号变化。未签名 IPA 内应用标识为 com.taoxue.study。经 MiniZip、libarchive 和 unzip 检查，私有分支回下载解压后文件一致。TX21.ipa 共 23,150,235 字节，SHA-256 为 <code>5c74c86ca11c11ad95ad3ec7141303ced800654a460fc720ef1ddb934b9048d5</code>。
- 覆盖安装取决于签名团队和实际应用标识。模拟器没有测试闪签、真机手写笔、耗电或温升。以下是以前版本的验证记录。

# 涛学 2.0（23）验证

[覆盖安装与操作说明](README.md)　·　[做题与书写图解](docs/2.0/TX20-guide.pdf)　·　[Actions 检查日志](https://github.com/C4hc6ghghc-lang/Taoxue/actions/runs/52136821683)　·　[源码 7f602f1](https://github.com/C4hc6ghghc-lang/Taoxue/commit/7f602f1a195f78571fc400538357e1a8789c764f)

## 做一道跨页题

示例讲义的第 156 页。左图可以直接选笔色、调粗细，右图为本页接纸加书桌草稿。图片可点开看原始分辨率。

| 笔色快选 | 题目、接纸与草稿 |
| --- | --- |
| [![笔色](docs/2.0/iPad-workspace-ink.png)](docs/2.0/iPad-workspace-ink.png) | [![演算](docs/2.0/iPad-workspace-study.png)](docs/2.0/iPad-workspace-study.png) |

下列 PDF 由 iPad 模拟器里的应用直接生成。第二份专门加入长文字和横跨图块的红色笔迹，方便检查截断、漏字与笔迹断点。

[自制示例原文](docs/2.0/practice-source.pdf)　·　[只导出 156 至 157 页](docs/2.0/practice-clean.pdf)　·　[带左侧半张和文字续页](docs/2.0/practice-spread.pdf)　·　[右侧一张与左侧两张](docs/2.0/practice-wide.pdf)

## 实际界面

模拟器运行调试版，示例资料和笔迹由测试程序创建。横屏按模拟器的横向尺寸布局。界面状态和实际视图由程序驱动，未逐项用手指点按，也未验证实体设备旋转。

| 操作 | iPad Air 11 英寸 M3 | iPhone 17 |
| --- | --- |
| 书桌与最近书写 | [查看](docs/2.0/iPad-recent.png) | [查看](docs/2.0/iPhone-17-recent.png) |
| 晴海 | [查看](docs/2.0/iPad-sea.png) | [查看](docs/2.0/iPhone-17-sea.png) |
| 青竹 | [查看](docs/2.0/iPad-pine.png) | [查看](docs/2.0/iPhone-17-pine.png) |
| 暮紫 | [查看](docs/2.0/iPad-iris.png) | [查看](docs/2.0/iPhone-17-iris.png) |
| 切换本子 | [查看](docs/2.0/iPad-switch.png) | [查看](docs/2.0/iPhone-17-switch.png) |
| 资料库 | [查看](docs/2.0/iPad-library.png) | [查看](docs/2.0/iPhone-17-library.png) |
| 整理资料 | [查看](docs/2.0/iPad-actions.png) | [查看](docs/2.0/iPhone-17-actions.png) |
| 放大教材 | [查看](docs/2.0/iPad-workspace-textbook.png) | [查看](docs/2.0/iPhone-17-workspace-textbook.png) |
| 返回刚才的题 | [查看](docs/2.0/iPad-workspace-return.png) | [查看](docs/2.0/iPhone-17-workspace-return.png) |
| 笔色快选 | [查看](docs/2.0/iPad-workspace-ink.png) | [查看](docs/2.0/iPhone-17-workspace-ink.png) |
| 试笔与设置 | [查看](docs/2.0/iPad-panel-ink.png) | [查看](docs/2.0/iPhone-17-panel-ink.png) |
| 查找正文 | [查看](docs/2.0/iPad-panel-find.png) | [查看](docs/2.0/iPhone-17-panel-find.png) |
| 导出接纸预览 | [查看](docs/2.0/iPad-panel-pdf.png) | [查看](docs/2.0/iPhone-17-panel-pdf.png) |
| 教材与草稿 | [查看](docs/2.0/iPad-workspace-paired.png) | [查看](docs/2.0/iPhone-17-workspace-paired.png) |
| 单独放大 | [查看](docs/2.0/iPad-workspace-solo.png) | [查看](docs/2.0/iPhone-17-workspace-solo.png) |
| 精简工具栏 | [查看](docs/2.0/iPad-workspace-quiet.png) | [查看](docs/2.0/iPhone-17-workspace-quiet.png) |
| 放大草稿 | [查看](docs/2.0/iPad-workspace-detail.png) | [查看](docs/2.0/iPhone-17-workspace-detail.png) |
| 分栏设置 | [查看](docs/2.0/iPad-workspace-commands.png) | [查看](docs/2.0/iPhone-17-workspace-commands.png) |
| 书写设置 | [查看](docs/2.0/iPad-workspace-tools.png) | [查看](docs/2.0/iPhone-17-workspace-tools.png) |
| 页面设置 | [查看](docs/2.0/iPad-workspace-page.png) | [查看](docs/2.0/iPhone-17-workspace-page.png) |
| 两侧同时写 | [查看](docs/2.0/iPad-workspace-triple.png) | 仅宽屏 iPad |
| 接右边 · 半张 | [查看](docs/2.0/iPad-workspace-half.png) | [查看](docs/2.0/iPhone-17-workspace-half.png) |
| 接左边 · 一张 | [查看](docs/2.0/iPad-workspace-left.png) | [查看](docs/2.0/iPhone-17-workspace-left.png) |
| 接右边 · 两张 | [查看](docs/2.0/iPad-workspace-double.png) | [查看](docs/2.0/iPhone-17-workspace-double.png) |
| 放大接纸 | [查看](docs/2.0/iPad-workspace-zoom.png) | [查看](docs/2.0/iPhone-17-workspace-zoom.png) |
| 切换到文字 | [查看](docs/2.0/iPad-workspace-text.png) | [查看](docs/2.0/iPhone-17-workspace-text.png) |
| 接纸与草稿 | [查看](docs/2.0/iPad-workspace-study.png) | [查看](docs/2.0/iPhone-17-workspace-study.png) |
| 淡彩 · 常用工具 | [查看](docs/2.0/iPad-workspace-tint.png) | [查看](docs/2.0/iPhone-17-workspace-tint.png) |
| 淡彩 · 更多操作 | [查看](docs/2.0/iPad-workspace-more.png) | [查看](docs/2.0/iPhone-17-workspace-more.png) |
| 下方笔记 | [查看](docs/2.0/iPad-workspace-note.png) | [查看](docs/2.0/iPhone-17-workspace-note.png) |
| 拖高笔记 | [查看](docs/2.0/iPad-workspace-note-tall.png) | [查看](docs/2.0/iPhone-17-workspace-note-tall.png) |
| 笔记全屏 | [查看](docs/2.0/iPad-workspace-note-full.png) | [查看](docs/2.0/iPhone-17-workspace-note-full.png) |
| 经典布局 | [查看](docs/2.0/iPad-workspace-classic.png) | [查看](docs/2.0/iPhone-17-workspace-classic.png) |
| 覆盖后的书桌 | [查看](docs/2.0/iPad.png) | [查看](docs/2.0/iPhone-17.png) |
| 切换布局 | [查看](docs/2.0/iPad-layout.png) | [查看](docs/2.0/iPhone-17-layout.png) |
| 导入回执 | [查看](docs/2.0/iPad-receipt.png) | [查看](docs/2.0/iPhone-17-receipt.png) |
| 答题卡制作 | [查看](docs/2.0/iPad-exam.png) | [查看](docs/2.0/iPhone-17-exam.png) |

## 原位升级、保存与文件

- 两款模拟器都先安装由 1.9（18）源码构建的调试版，通过 1.9 保存路径写入 PDF、图钉、两条 PencilKit 笔迹和一份折起的左侧页笔记。覆盖安装 2.0 调试版，检查最近本子、旧笔迹、手写和文字笔记、接纸方向、折叠状态及原文件。
- 读取约 315.2 MB 的合成 PDF，文件大小主要来自内嵌附件。测试本机收件箱、重复收取、出错隔离、重启后读回和批注。iPad 模拟器另检查了文件选择器能否弹出。真实网盘登录、下载速度和厂商的系统扩展尚未验证。
- 1,216 页批注本由两页自制讲义交替组成。检查第 156 页跳到第 471 页再返回的页码、缩放与横向位置，检查跨页连续显示、独立草稿和接纸的笔迹、撤销、重做、分栏切换、调笔及重开后切换本子。
- 选取两页导出，检查纸面宽度对应原页的 1、1.5、2 和 3 倍。文字另起 A4，核对 94 条记录和末尾标记，下一题仍为原页宽度。用独立 PDF 阅读器以两种倍率渲染，检查横跨图块的连续彩色笔迹。用 MuPDF 和 Poppler 的内容流顺序比较导出的中文正文与源文件文字，统一空白和 Unicode 兼容形式，校正前后逐页渲染对比。另检查五科练习答题卡的 A3 纸型和红色印刷区域。未进行实体打印和读卡机验证。
- 两台模拟器都以同一份收件箱笔记重复收取，检查不会多出第二本。整库备份完成后恢复，逐一核对笔记与资料 ID、315 MB 资料页数与第 156 页笔记。备份恢复只在模拟器的临时资料库进行。
- 两台模拟器分别对原件和重新排序的批注本搜索，检查「单调性」命中了全部 608 个对应页。仅有 PDF 文字层时才支持正文查找。系统重绘后出现特定 Type 1 字体编码错位时，只有原字形与字符能逐一匹配的情况才会校正新导出文件。排版和向量文字外观不变。其他字体、受限文件及不同阅读软件的文字提取效果可能有差异。

### 重现导出与兼容检查

- 从上面的 Actions 运行下载并解压 <code>Taoxue-simulator</code>。安装 PyMuPDF、NumPy 和 Poppler 后运行 <code>python3 ci/check_print.py 解压目录</code>。脚本核对两页的全文、笔迹接缝、接纸方向对应的纸型和续页，用两份首次打开的文件比较校正文字表前后的画面。原文与笔记只取自自动生成的样本。
- <code>bash ci/core.sh --upgrade</code> 从本地提交 <code>a992ca2</code> 取 1.9 的存档代码。旧版写出含一份 315.2 MB 文件、1,216 页元数据和手写笔迹模拟数据的备份，2.0 读回并另存，旧版再读。用独立工具复核两次 CRC，并在 1%、50%、99% 和最后一次进度回调模拟取消恢复。备份格式互读只测试了这组共用字段，不能据此直接降级应用。

## 保存性能

在 Linux 的 Swift 优化构建中运行 <code>bash ci/core.sh --perf</code>，两种模式各保存 21 次。样本包含 1,216 页教材、第 156 页笔记和 3000 × 3000 草稿。每次更新阅读位置和两块模拟笔迹数据，合计 80 KiB。字节数只计索引，用时包括写入两块数据和清理旧文件。每组结束重读并对照全部页面与阅读位置。

| 保存方式 | 平均索引大小 | 用时中位数 | 第 95 百分位 |
| --- | ---: | ---: | ---: |
| 每次完整写入 | 860,495 字节 | 52.982 毫秒 | 58.125 毫秒 |
| 增量写入 | 2,589 字节 | 4.254 毫秒 | 7.637 毫秒 |

这是同一台开发机对模拟数据的前后对照。真实笔迹的编码、硬件触控、发热和续航需在 iPad 上测试。

- <code>bash ci/core.sh</code> 在本地和 macOS 运行 186 项检查。含旧版恢复、保存中断、乱序保存、完整备份、重排与删除、目录筛选、精细翻页、笔型记忆及 PDF 范围。另覆盖 1,260 组视窗与倍率、2,162 组工具宽度和页码、100 组低功耗图片解码预算。
- <code>bash ci/core.sh --stress</code> 验证连续移动与恢复、72 次被替代的写入、288 次文件读取。最终保留 146 个有效文件，无废弃或临时文件。<code>bash ci/core.sh --calendar</code> 比对四个时区各 1,095 日的时长。
- <code>bash ci/core.sh --replay</code> 从旧版索引开始，跨越 64 页阈值，反复换页、改接纸、换本、加页、删页和排序。420 次中有 343 次增量保存、22 次完整保存、32 次模拟新笔迹写完但索引尚未提交就中断、23 次取消。每轮重开对比整本数据，逐一核对共 65,349 次笔迹文件读取和所属页面。
- 总页数达到 64 页后，小范围修改可使用一个累积的变更文件。超过 64 个页面改动、增删页、重排或换库会重新写入完整索引。索引和变更文件有对应版本标识。请使用应用里的完整备份转移数据，勿只复制 <code>library.json</code> 或直接回装旧版。

## 安装包

- 私有仓库使用标准 macOS 运行器和 Xcode 26.3 编译 arm64 版本。对比 1.9 和 2.0 的 Info.plist 共 36 项，只有版本和构建号变化。应用标识仍为 <code>com.taoxue.study</code>。
- 将未签名产物装入兼容 ZIP 容器。应用内容与 Actions 原包逐文件相同，保留可执行权限，已用 unzip、MiniZip 和 libarchive 检查。从私有分支重新下载 ZIP 并解压比对，内部 IPA 与交付文件逐字节相同。
- **TX20.ipa** 为 23,092,619 字节。SHA-256 为 <code>470fa7b97e0105b75182af38189da6cfd58778acecde7d4bdbfe19a1c31d4685</code>。
- 模拟器覆盖测试不涉及闪签。真机能否直接覆盖取决于签名后的应用标识和团队。请保留旧版并先备份，安装时沿用原签名配置。

# 涛学 1.9（18）验证

[安装指引](README.md)　·　[五页上手图解](docs/1.9/TX19-guide.pdf)　·　[构建与检查日志](https://github.com/C4hc6ghghc-lang/Taoxue/actions/runs/52030091148)　·　[源码 a992ca2](https://github.com/C4hc6ghghc-lang/Taoxue/commit/a992ca2f5212cd5814013e42eac153d393d29fb0)

## 页边笔记

这两张图使用同一份示例数学讲义。左图为默认黑白界面，右图开启淡彩、换到左边接纸并同时打开书桌草稿。点图片可查看大图。

| 标准半张 | 同时开草稿 |
| --- | --- |
| [![右边半张](docs/1.9/iPad-workspace-half.png)](docs/1.9/iPad-workspace-half.png) | [![混合书写](docs/1.9/iPad-workspace-study.png)](docs/1.9/iPad-workspace-study.png) |

## 模拟器截图

以下为实际应用的调试版，教材、笔迹和笔记为合成样本。iPad 编辑器使用横屏尺寸，未验证实体设备旋转。

| 功能 | iPad Air 11 英寸 M3 | iPhone 17 |
| --- | --- |
| 接右边 · 半张 | [查看](docs/1.9/iPad-workspace-half.png) | [查看](docs/1.9/iPhone-17-workspace-half.png) |
| 接左边 · 一张 | [查看](docs/1.9/iPad-workspace-left.png) | [查看](docs/1.9/iPhone-17-workspace-left.png) |
| 接右边 · 两张 | [查看](docs/1.9/iPad-workspace-double.png) | [查看](docs/1.9/iPhone-17-workspace-double.png) |
| 放大接纸 | [查看](docs/1.9/iPad-workspace-zoom.png) | [查看](docs/1.9/iPhone-17-workspace-zoom.png) |
| 切换到文字 | [查看](docs/1.9/iPad-workspace-text.png) | [查看](docs/1.9/iPhone-17-workspace-text.png) |
| 接纸与书桌草稿 | [查看](docs/1.9/iPad-workspace-study.png) | [查看](docs/1.9/iPhone-17-workspace-study.png) |
| 淡彩 · 常用工具 | [查看](docs/1.9/iPad-workspace-tint.png) | [查看](docs/1.9/iPhone-17-workspace-tint.png) |
| 淡彩 · 更多操作 | [查看](docs/1.9/iPad-workspace-more.png) | [查看](docs/1.9/iPhone-17-workspace-more.png) |
| 书桌 | [查看](docs/1.9/iPad.png) | [查看](docs/1.9/iPhone-17.png) |
| 界面布局 | [查看](docs/1.9/iPad-layout.png) | [查看](docs/1.9/iPhone-17-layout.png) |
| 资料库 | [查看](docs/1.9/iPad-library.png) | [查看](docs/1.9/iPhone-17-library.png) |
| 整理资料 | [查看](docs/1.9/iPad-actions.png) | [查看](docs/1.9/iPhone-17-actions.png) |
| 放大教材 | [查看](docs/1.9/iPad-workspace-textbook.png) | [查看](docs/1.9/iPhone-17-workspace-textbook.png) |
| 教材与草稿 | [查看](docs/1.9/iPad-workspace-paired.png) | [查看](docs/1.9/iPhone-17-workspace-paired.png) |
| 单独放大 | [查看](docs/1.9/iPad-workspace-solo.png) | [查看](docs/1.9/iPhone-17-workspace-solo.png) |
| 精简工具栏 | [查看](docs/1.9/iPad-workspace-quiet.png) | [查看](docs/1.9/iPhone-17-workspace-quiet.png) |
| 放大草稿 | [查看](docs/1.9/iPad-workspace-detail.png) | [查看](docs/1.9/iPhone-17-workspace-detail.png) |
| 分栏设置 | [查看](docs/1.9/iPad-workspace-commands.png) | [查看](docs/1.9/iPhone-17-workspace-commands.png) |
| 书写设置 | [查看](docs/1.9/iPad-workspace-tools.png) | [查看](docs/1.9/iPhone-17-workspace-tools.png) |
| 页面设置 | [查看](docs/1.9/iPad-workspace-page.png) | [查看](docs/1.9/iPhone-17-workspace-page.png) |
| 两侧同时写 | [查看](docs/1.9/iPad-workspace-triple.png) | 仅宽屏 iPad |
| 本页笔记 | [查看](docs/1.9/iPad-workspace-note.png) | [查看](docs/1.9/iPhone-17-workspace-note.png) |
| 拖高笔记 | [查看](docs/1.9/iPad-workspace-note-tall.png) | [查看](docs/1.9/iPhone-17-workspace-note-tall.png) |
| 笔记全屏 | [查看](docs/1.9/iPad-workspace-note-full.png) | [查看](docs/1.9/iPhone-17-workspace-note-full.png) |
| 经典布局 | [查看](docs/1.9/iPad-workspace-classic.png) | [查看](docs/1.9/iPhone-17-workspace-classic.png) |

## 检查范围

- 在两款模拟器先运行 1.8（17）调试版，写入两条 PencilKit 笔迹、PDF、图钉以及带文字和两条笔迹的旧版页笔记。覆盖安装 1.9 调试版，确认旧笔记、两份手写数据和最近使用的本子可以读取。
- 由两页自制数学材料交替组成 1,216 页批注本。将第 156 页的本页笔记接到原页，依次测试右半张、左一张、右两张、放大、切到第 157 页、返回、收起重开、切回下方文字和另开书桌草稿。检查接纸尺寸、左右顺序、页数、原始纸张、图文对象和笔迹数量。资料与接纸使用两个撤销记录。测试由代码在模拟器驱动界面状态和实际视图，未模拟手指拖动及每一次点击。
- 在简约界面测试默认黑白和晴海淡彩，运行时切换到经典布局并切回。检查精简工具栏、单栏放大还原、下方笔记高度与全屏切换、重做和撤销。文字放在下方笔记中，页边接纸显示手写。普通批注 PDF 和打印延续原版排版，接纸存在可编辑资料和完整备份中。
- 本地和 Xcode 运行 <code>bash ci/core.sh</code>，共 111 项检查。含 96 个左右接纸组合，1,260 组大纸视窗和倍率测试，存储、旧版解码、可编辑分享和备份恢复。
- <code>bash ci/core.sh --stress</code> 检查 72 轮替换、移动及恢复，288 次模拟内容读回，无遗留临时文件。<code>bash ci/core.sh --calendar</code> 在四个时区比对 4,380 组时长。
- 导入约 315.2 MB 的合成 PDF（主要大小来自附件），检查重复收取、重新读取、批注输出及 A4 纸张尺寸。未连接真实网盘。
- Xcode 26.3 生成未签名 arm64 真机包。核对 1.8 与 1.9 包的 36 项应用配置，仅版本和构建号不同，应用标识仍为 <code>com.taoxue.study</code>。TX19.ipa 使用普通 ZIP 存储模式，内容与 Actions 构建逐文件一致，已通过 unzip、MiniZip 和 libarchive。另从私有分支下载，解压后逐字节一致。
- TX19.ipa 为 22,104,411 字节。SHA-256 为 <code>b76c26bc4e4ea987a1ed39521c0701e802bfa61552783d26e320a29fa715ba0b</code>。
- 真机签名、平替笔的跟手程度、长时间使用的温度和耗电量需要真机验证，模拟器结果不能保证这些表现。

# 涛学 1.8（17）验证

[安装指引](README.md)　·　[五页上手图解](docs/1.8/TX18-guide.pdf)　·　[构建与检查日志](https://github.com/C4hc6ghghc-lang/Taoxue/actions/runs/51965825639)　·　[源码 530a1d6](https://github.com/C4hc6ghghc-lang/Taoxue/commit/530a1d64e6de24692e3f4f0cdeed5a549e5a2d8c)

## 同一张 3000 × 3000 草稿，放大到 2 倍

在旧版与新版的真实书写视图中放入同一张测试纸，使用相同的 20 点方格、数学小字和公式。截取左上角 338 × 372 点，直接保存原始 PNG。点下面的图看原始大小，网页缩略图会再次缩放。

| iPad · 1.7 | iPad · 1.8 |
| --- | --- |
| [![旧版草稿](docs/1.8/iPad-clarity-old.png)](docs/1.8/iPad-clarity-old.png) | [![新版草稿](docs/1.8/iPad-clarity-new.png)](docs/1.8/iPad-clarity-new.png) |

从 1.8 开始，纸面的分块按屏幕倍率绘制，连续视图使用 PencilKit 自己的缩放。单块最多 768 × 768 像素。缩放中复用附近图块，结束后按当前倍率更新。放大的 PDF 底页补绘来自源文件，扫描件仍受原图分辨率限制。两张对照图中未显出测试脚本另外添加的曲线，只用它们比较格线和排版文字。手写样例见下方「教材与草稿」「放大草稿」「笔记全屏」截图。

在上方两张 iPad 原图的左下方各选取三条水平线进行比对。以线条红色通道相对白底差值的一半为阈值，第 240、280、320 点附近的线宽在 1.7 分别为 5、8、8 像素，在 1.8 均为 3 像素。该测量只用于观察这份样本的格线边缘。

## 模拟器截图

以下为实际应用的调试版，教材、笔迹和笔记为合成样本。iPad 编辑器使用横屏尺寸，未验证实体设备旋转。

| 功能 | iPad Air 11 英寸 M3 | iPhone 17 |
| --- | --- |
| 对照 · 1.7 | [查看](docs/1.8/iPad-clarity-old.png) | [查看](docs/1.8/iPhone-17-clarity-old.png) |
| 对照 · 1.8 | [查看](docs/1.8/iPad-clarity-new.png) | [查看](docs/1.8/iPhone-17-clarity-new.png) |
| 书桌 | [查看](docs/1.8/iPad.png) | [查看](docs/1.8/iPhone-17.png) |
| 界面布局 | [查看](docs/1.8/iPad-layout.png) | [查看](docs/1.8/iPhone-17-layout.png) |
| 资料库 | [查看](docs/1.8/iPad-library.png) | [查看](docs/1.8/iPhone-17-library.png) |
| 整理资料 | [查看](docs/1.8/iPad-actions.png) | [查看](docs/1.8/iPhone-17-actions.png) |
| 放大教材 | [查看](docs/1.8/iPad-workspace-textbook.png) | [查看](docs/1.8/iPhone-17-workspace-textbook.png) |
| 教材与草稿 | [查看](docs/1.8/iPad-workspace-paired.png) | [查看](docs/1.8/iPhone-17-workspace-paired.png) |
| 单独放大 | [查看](docs/1.8/iPad-workspace-solo.png) | [查看](docs/1.8/iPhone-17-workspace-solo.png) |
| 精简工具栏 | [查看](docs/1.8/iPad-workspace-quiet.png) | [查看](docs/1.8/iPhone-17-workspace-quiet.png) |
| 放大草稿 | [查看](docs/1.8/iPad-workspace-detail.png) | [查看](docs/1.8/iPhone-17-workspace-detail.png) |
| 分栏设置 | [查看](docs/1.8/iPad-workspace-commands.png) | [查看](docs/1.8/iPhone-17-workspace-commands.png) |
| 书写设置 | [查看](docs/1.8/iPad-workspace-tools.png) | [查看](docs/1.8/iPhone-17-workspace-tools.png) |
| 页面设置 | [查看](docs/1.8/iPad-workspace-page.png) | [查看](docs/1.8/iPhone-17-workspace-page.png) |
| 两侧同时写 | [查看](docs/1.8/iPad-workspace-triple.png) | 仅宽屏 iPad |
| 本页笔记 | [查看](docs/1.8/iPad-workspace-note.png) | [查看](docs/1.8/iPhone-17-workspace-note.png) |
| 拖高笔记 | [查看](docs/1.8/iPad-workspace-note-tall.png) | [查看](docs/1.8/iPhone-17-workspace-note-tall.png) |
| 笔记全屏 | [查看](docs/1.8/iPad-workspace-note-full.png) | [查看](docs/1.8/iPhone-17-workspace-note-full.png) |
| 经典布局 | [查看](docs/1.8/iPad-workspace-classic.png) | [查看](docs/1.8/iPhone-17-workspace-classic.png) |

## 检查范围

- iPhone 17、iPad Air 11 英寸 M3 模拟器先运行 1.7（16）调试版，保存两条 PencilKit 笔迹、PDF、图钉和最近打开的本子。保留数据安装 1.8，读回旧数据并检查笔迹和图钉目标页。
- 用两页自制数学 PDF 交替组成 1,216 页批注本。检查末页和第 156 页跳转、放大后出现源页细节、收放分栏、切换布局、调整页笔记高度、全屏和还原、重做撤销和保存。检查相应的画布、历史记录及页面是否保留。测试直接驱动应用状态，不模拟每次触屏操作。
- 连续书写模式加载 3000 × 3000 草稿，检查不同倍率与滚动位置下的纸笔坐标、倍率、可见图块数量和撤销记录。iPad 另检查两侧草稿同时可见。运行 <code>bash ci/core.sh</code> 通过 106 项核心检查，其中纸面几何计算覆盖 1,260 组场景。
- <code>bash ci/core.sh --stress</code> 检查 72 轮替换、移动及恢复，288 次模拟内容读回，无遗留临时文件。<code>bash ci/core.sh --calendar</code> 在四个时区比对 4,380 组时长。
- 导入约 315.2 MB 的合成 PDF（主要大小来自附件），检查重复收取、重新读取、批注输出及 A4 纸张尺寸。未连接真实网盘。
- Xcode 26.3 生成未签名 arm64 真机包。核对 1.7 与 1.8 包的 36 项应用配置，仅版本和构建号不同，应用标识仍为 <code>com.taoxue.study</code>。TX18.ipa 使用普通 ZIP 存储模式，内容与 Actions 构建逐文件一致，已通过 unzip、MiniZip 和 libarchive。另从私有分支下载，解压后逐字节一致。
- TX18.ipa 为 21,905,139 字节。SHA-256 为 <code>9505a8d60f65980e1396f59e2058b1c911620a3863e7f4504bf8de96e6990e72</code>。
- 真机签名、平替笔的跟手程度、长时间使用的温度和耗电量需要真机验证，模拟器结果不能保证这些表现。

# 涛学 1.7（16）验证

[安装指引](README.md)　·　[四页上手图解](docs/1.7/TX17-guide.pdf)　·　[构建与检查日志](https://github.com/C4hc6ghghc-lang/Taoxue/actions/runs/51932007376)　·　[代码版本 23e8867](https://github.com/C4hc6ghghc-lang/Taoxue/commit/23e88677a5a0576e14415754bf22feb98895c635)

## 模拟器截图

以下截图来自运行中的 iOS 模拟器。笔记和教材均为测试样本。横屏图是给编辑器设置横屏尺寸后，在 iPad 模拟器中截取的画面。

| 功能 | iPad Air 11 英寸 M3 | iPhone 17 |
| --- | --- | --- |
| 书桌 | [侧栏](docs/1.7/iPad.png) | [底栏](docs/1.7/iPhone-17.png) |
| 外观 | [切换布局](docs/1.7/iPad-layout.png) | [切换布局](docs/1.7/iPhone-17-layout.png) |
| 资料库 | [文件与导入](docs/1.7/iPad-library.png) | [文件与导入](docs/1.7/iPhone-17-library.png) |
| 整理资料 | [就地展开](docs/1.7/iPad-actions.png) | [就地展开](docs/1.7/iPhone-17-actions.png) |
| 工具 | [书写](docs/1.7/iPad-workspace-tools.png) · [页面](docs/1.7/iPad-workspace-page.png) | [书写](docs/1.7/iPhone-17-workspace-tools.png) · [页面](docs/1.7/iPhone-17-workspace-page.png) |
| 批注与演算 | [双栏](docs/1.7/iPad-workspace-paired.png) · [三栏](docs/1.7/iPad-workspace-triple.png) | [上下分栏](docs/1.7/iPhone-17-workspace-paired.png) |
| 简约布局 | [分栏操作](docs/1.7/iPad-workspace-commands.png) | [分栏操作](docs/1.7/iPhone-17-workspace-commands.png) |
| 经典布局 | [旧版工具栏](docs/1.7/iPad-workspace-classic.png) | [旧版工具栏](docs/1.7/iPhone-17-workspace-classic.png) |
| 本页笔记 | [打字与手写](docs/1.7/iPad-workspace-note.png) | [手写与文字切换](docs/1.7/iPhone-17-workspace-note.png) |

![在工具栏下方展开分栏操作](docs/1.7/iPad-workspace-commands.png)
![教材和两侧草稿](docs/1.7/iPad-workspace-triple.png)
![教材下方的独立笔记](docs/1.7/iPad-workspace-note.png)

## 验证结果

- 两台模拟器先安装 1.6（14，2df87bf）并写入测试资料。保留应用数据，安装 1.7 调试版，读回最近打开的笔记、两条 PencilKit 笔迹、PDF 和指向第 2 页的图钉。
- 用两页自制数学 PDF 交替组成 1,216 页批注本。测试跳至末页、第 156 页与 157 页连续显示、调整分栏比例与换位、独立缩放、草稿收起重开、本页文字及手写笔记、撤销和持久化。另检查每个笔具图标可用、打开本页笔记能看见原有笔迹。iPad 另测双侧同时显示。
- 在双栏编辑器运行时切换「简约 → 经典 → 简约」，检查实际偏好值、同一页和同一草稿、滚动视图及撤销对象身份、笔迹数量和笔记内容。测试驱动直接设置程序状态并检查视图，未自动模拟每一次手指点击。
- 用约 315.2 MB 的合成 PDF 检查收件、重复收取和重新读取。体积主要来自嵌入的测试文件。另测导入失败隔离、预览、批注导出、打印尺寸和 iPad 系统文件选择器呈现。
- 本地和 Xcode 各通过 102 项核心检查，运行命令为 <code>bash ci/core.sh</code>。新增导航映射、操作区切换、窄屏布局、暂停与跨午夜计时、六小时庆祝和统计一致性测试。
- 本地运行 <code>bash ci/core.sh --stress</code>，对 1,216 页索引和两张 3000 × 3000 草稿进行 72 轮写入替换、移动与恢复，核对 288 份模拟笔迹内容，收尾没有残留临时文件。该项使用模拟字节流，PencilKit 另在模拟器里验证。
- 用 <code>bash ci/core.sh --calendar</code> 验证四个时区各 365 天的暂停、跨天和六小时庆祝时间。共比对 4,380 组按日、周、月统计的学习时长，精简计算与完整报告一致。

## 分发与限制

原始应用为 Xcode 生成的未签名 arm64 真机包。与 1.6 的原始应用配置相比，共核对 36 项，仅版本和构建号变化。应用标识保持 <code>com.taoxue.study</code>。TX17.ipa 使用兼容 ZIP 格式，包内文件均与本次构建原件逐字节比对，已用 unzip、MiniZip 和 libarchive 验证。另从私有分支重新下载 ZIP，核对其中只有同一份 IPA。

- TX17.ipa 共 21,755,859 字节，SHA-256 为 <code>45546ad915746d4201643deec009f407b4151da72ade100fda38898e3c9100bb</code>。
- 重新签名后大小及校验值会改变。闪签的实际应用标识、签名团队和真机覆盖结果无法从未签名包确认。
- 模拟器无法验证第三方笔的防误触、自动旋转手感、连续书写耗电和发热，也没有登录真实网盘。计时器改为按下一次事件唤醒，未对真机节电比例作估计。

# 涛学 1.6 验证

[构建 14 和检查日志](https://github.com/C4hc6ghghc-lang/Taoxue/actions/runs/51900560430)　·　[代码版本 2df87bf](https://github.com/C4hc6ghghc-lang/Taoxue/commit/2df87bf7ab7c7be24bd16f9d7a87cabf76be9c70)

本地和 Xcode 的核心检查覆盖了 86 项数据与行为规则。新用例包括旧草稿引用、拖动边界、左右换位、跨页保留、重排后的笔迹归属、备份恢复、跨设备复制及过期写入作废。可以在仓库根目录执行 `bash ci/core.sh`。

通过 `bash ci/core.sh --stress` 在本地用 1,216 页索引和 2 张 3000 × 3000 的草稿做了 72 轮保存测试。每轮对调页面、准备两批写入、放弃旧批并从磁盘读取教材、随手记和两张草稿的内容。共核对 288 份模拟笔迹数据，末尾比对整库备份恢复结果和目录引用。该项用固定字节模拟已序列化的笔迹，真实 PencilKit 数据另由模拟器验证。

### iOS 模拟器

- 在 iPhone 17 和 iPad Air 11 英寸 M3 模拟器先构建并安装 1.5（12，66c59b6），用调试入口写入样本，再原位安装 1.6。验证笔迹、图钉、PDF 和最近打开记录。
- 以两页自制数学 PDF 交替生成 1,216 个批注页。检查首尾跳转、第 156 和 157 页跨缝、同一份旧草稿与第二份新草稿、独立缩放、收起重开、撤销重做、保存后从磁盘读回。笔记面板绘图后撤销，核对本页的文字和手写笔迹，并检查其他页面不会出现这条笔记。
- 平板宽屏测试在模拟器中按横屏尺寸摆放真实编辑器，检查左右两份草稿和中间教材同时显示。测试驱动只编入模拟器调试目标。未验证真机自动旋转、真实笔尖、手掌防误触、发热、续航或闪签证书。
- 独立测试 315.2 MB 两页合成 PDF 的分享收取、重复收取及重新打开，另测导入失败隔离、系统文件选择器呈现、打印尺寸与批注导出。没有使用私人课本或用户签名。

[本页笔记](docs/1.6/iPad-workspace-note.png) · [双栏](docs/1.6/iPad-workspace-paired.png) · [三栏](docs/1.6/iPad-workspace-triple.png) · [手机笔记](docs/1.6/iPhone-17-workspace-note.png) · [手机分栏](docs/1.6/iPhone-17-workspace-paired.png)

### 分发包

`TX16.ipa` 使用普通 ZIP 结构、无加密、无 ZIP64，内部使用存储模式。包内每个文件与 Xcode 构建逐字节相同。已核对原有应用标识、可执行文件、文档类型、系统版本和设备系列。使用 unzip、MiniZip、libarchive 验证，并从 GitHub 分支压缩包再次取出 IPA 进行比对。

- 文件大小为 21,116,971 字节。
- IPA SHA-256 为 `3b1c62cb780d4ca36da80661110447e12ce7c836eb53fe01849589d7671b7eea`。
- [安装步骤](README.md) · [原始 Xcode 产物](https://github.com/C4hc6ghghc-lang/Taoxue/actions/runs/51900560430)。签名后文件大小和校验值会变化。

# 涛学 1.5 验证

[构建及测试记录](https://github.com/C4hc6ghghc-lang/Taoxue/actions/runs/51755205898)。本地和 Xcode 的 60 项检查包括 1,216 页混合尺寸的页缝定位、每页对应的滑块位置、左右分栏互换后的位移方向、资料依赖保留、草稿解绑及备份还原。

在两台模拟器上先从 52b1672 构建 1.4，写入笔迹与资料，再安装 1.5。连续批注测试用两页 PDF 交替作为 1,216 个页面的底图，跳到末页和第 156 页，检查分栏顺序、交换位置、同时显示第 156 和 157 页、分别写入并重读主笔记与草稿的 PencilKit 测试笔迹，以及按项删除独立文件。原来的大文件测试另外使用 315.2 MB 的两页合成 PDF。

[iPad 资料库](https://github.com/C4hc6ghghc-lang/Taoxue/blob/taoxue15-download/iPad-library.png) · [iPad 分栏](https://github.com/C4hc6ghghc-lang/Taoxue/blob/taoxue15-download/iPad-flow.png) · [iPhone 分栏](https://github.com/C4hc6ghghc-lang/Taoxue/blob/taoxue15-download/iPhone-17-flow.png)

没有使用用户真实课本或签名。测试程序直接驱动页面定位、分栏和笔迹写入方法。真实设备的触控手感、长文档滚动帧率、续航、温升和第三方签名覆盖安装仍需实机观察。

# 涛学 1.4 验证

[构建及测试记录](https://github.com/C4hc6ghghc-lang/Taoxue/actions/runs/51623065759)。本地用 `bash ci/core.sh` 运行 50 项检查。新增覆盖 1.3 答题卡反序列化、数学 19 题分值之和、语文作文跨栏计数、英语七选五、五科 A4 分页、配图、无后缀 PDF 和 300 题换栏。

`ci/smoke.sh` 从 1.3 提交 4754cf0 构建旧版，保存模拟的笔迹、资料和图钉后在模拟器覆盖安装 1.4。通过 NSItemProvider 文件表示、独立的失效文件及收件目录检查本地副本、重复收取和源文件删除后的读取。iPad 还要实际显示系统文件选择器并保存窗口截图。五科练习样张由同一份 Swift 渲染代码在 iPad 模拟器导出。

`ci/fixture.py` 生成一份长 315,200,957 字节的两页 PDF，体积主要来自内嵌的测试文件。模拟器将这份 PDF 写入测试应用的 Documents/Inbox，调用与共享入口相同的处理方法。这个测试能检查大文件传输、索引与预览，不能代表数百页扫描书的翻页开销。没有调用用户 iPad 上的文件服务，也没有从百度、夸克或第三方真机 App 发起实机共享。闪签重签后的权限、系统是否发出文件 URL、系统列表加载及真实触控仍需用真机验证。

# 涛学 1.3 验证

运行 `bash ci/core.sh`。42 项本地检查包含中断后重连原件、复制后原来源丢失、空文件隔离、PDF 引用重映射、七种物理尺寸、八种纸张、五科答题卡分页和清空保护。

工作流的模拟器检查会从 1.2 发布提交构建旧应用，在 Debug 专用入口保存书写样例。随后在同一台模拟器直接安装 1.3，核对书名、笔迹、PDF、图钉、最近打开记录。再检查本地多文件收取、无效文件隔离、重复收件、PDF 批注本复用和导出、A4 答题卡 PDF 的页面尺寸、3000 × 3000 画布的预览分辨率限制。测试记录和截图见各次工作流。

外部网盘是否提供原文件、锁定的文件 App、闪签重签身份、真机续航、打印机实际出纸及触控笔跟手度需要实机验证。模拟器里的样例只会在专用启动参数下创建，正式版不包含此入口。

# 涛学 1.2 验证

本地运行 `bash ci/core.sh`，共通过 31 项。新增项目覆盖五校选择、缩放锚点、图片平移及旋转命中、传送时保留原图和页码、资料单独接收、行间隔离、轻微抖动与折角保护。

启用工作流的 smoke 选项后，模拟器在首页和编辑页各截一张图。编辑页检查只在 Debug 模拟器中启用，检查切换工具后的 PencilKit 颜色与输入策略、图钉命中和新旧笔画隔离。平板还会打开第二页 PDF 供检查。

仍需实机验证实际触控笔识别、防误触、双指操作、隔空投送、签名覆盖安装与长时间书写的内存和发热。

# 涛学 1.1 本地验证

当前分支在 Linux 上使用 Swift 6.1 运行 `bash ci/core.sh`。原有十二项检查均通过。新增检查覆盖下列部分。

- 不含新增字段的旧版索引、原笔迹文件名、笔记内容和组件显隐
- 调色、玻璃开关、最近书写的笔记，含重启读取和完整备份还原
- 三个校园和小橘的网格二进制读取、有限浮点值、索引范围和截断拒绝
- 小橘骨骼编号、顶点权重归一化、十个动作的过渡和配套表情道具

使用 Blender 读取打包用网格渲染了正面、侧面。另用本地 OpenGL 渲染器按 Swift 动作采样值验证相机运动和骨骼形变。两类预览都不能证明 iOS 的最终画面或性能。

### 待 Xcode 和设备验证

1. 编译含 SceneKit、SwiftUI、PencilKit 的完整目标，检查 iOS 26 原生玻璃和 iOS 17 磨砂回退。检查 iPhone 竖横屏、iPad 分栏和资料库侧栏。
2. 在 1.0 数据副本上覆盖安装。长笔迹后立即翻页、来回切换书桌和专注、重启并核对页码、笔迹、标签、备份及计时。
3. 确认页角轻点及拖动、手指绘制、Apple Pencil 书写、单指平移、双指缩放和对象编辑互不冲突。测试画布空白区和拖动后适宽复位。
4. 检查校园旋转、双击、灯光、雨雪与夜景，查看小橘动画和庆祝。测量真机帧率、发热、内存、低电量和后台行为。核对信笺导出清晰度。

[1.1 第 4 次构建](https://github.com/C4hc6ghghc-lang/Taoxue/actions/runs/48984953821)已成功。下列 1.0 部分保留历史记录。

# 涛学 1.0 历史验证

## 已执行

先在 Debian Linux、Swift 6.1，再在 GitHub Actions 的 macOS、Xcode 26.3 上运行 `bash ci/core.sh`，检查应用 Swift 语法，编译 Foundation 核心模块并执行本地测试。输出如下。

```text
✓ 暂停后重启且不重复开始
✓ 按午夜拆分，排除暂停
✓ 只统计真实资料，不推断任务完成
✓ 拒绝重叠补录
✓ 超过六小时仅触发一次
✓ 索引保存与恢复
✓ 备份保留设置、计时与笔记身份
✓ 分块读写大文件
✓ 源文件重映射引用且隔离个人记录
✓ 拒绝长度不变但内容损坏的备份
✓ 拒绝截断文件
✓ Word 双页 ZIP、CRC 与 XML
```

工程结构检查已解析 project.pbxproj，确认共享 scheme 的目标 ID 与 Taoxue 一致，17 个应用源文件均在目标内，Tests/main.swift 未混入应用目标。Info.plist 已解析。七张资源图片可解码，图标为 1024 × 1024 RGB 且无透明通道。

## GitHub Actions 云端归档

- 私有仓库 [C4hc6ghghc-lang/Taoxue](https://github.com/C4hc6ghghc-lang/Taoxue)，默认分支 main，保留原有六个阶段提交。
- [第 1 次运行](https://github.com/C4hc6ghghc-lang/Taoxue/actions/runs/48976409377) 暴露出动画属性与 UIResponder.next 重名、阅读器类型推断问题。两处均在 228d0b0 修复。
- [第 2 次运行](https://github.com/C4hc6ghghc-lang/Taoxue/actions/runs/48976586181) 已通过 Xcode archive。架构验证的 lipo 参数顺序错误已在 e733aaf 修复。Runner 报告签名配置不完整。
- [第 3 次运行](https://github.com/C4hc6ghghc-lang/Taoxue/actions/runs/48976722275) 对 [e733aaf](https://github.com/C4hc6ghghc-lang/Taoxue/commit/e733aaf299a1bcf25c62b0e75f77e20e074a78a0) 完成 Release 真机归档和 IPA 上传。使用标准 macos-15、Xcode 26.3 和 iphoneos26.2 SDK。
- 下载后的 Actions 外层 ZIP 的 SHA-256 与 GitHub 提供的摘要一致。IPA 内部 ZIP 校验通过。已检查 Payload/Taoxue.app 的 Mach-O、Info.plist 与 Assets.car。应用名为涛学，版本 1.0 (3)，Bundle ID 为 com.taoxue.study，目标为 iPhone 与 iPad 的 arm64 真机，最低系统 17.0。
- Taoxue-unsigned.ipa 共 7,125,141 字节，不含签名和描述文件。SHA-256 为 `01b942208f4e78b91d006b9f19a6316f3fb0c06776bb58282cd3298ce81e672f`。

## 模拟器启动验证

第 3 次运行全程通过，单个 macOS 作业用时 2 分 58 秒。单独编译了同一提交的模拟器版本，在 iPhone 17 与 iPad Pro 13 英寸（M5）上分别安装并打开应用。启动 6 秒后确认进程存活，核对截图可见书桌首页和新建草稿纸入口。首次启动没有预置学习记录。

[查看 iPhone 17 原图](docs/launch/iPhone-17.png) · [查看 iPad Pro 原图](docs/launch/iPad.png)

启动验证没有覆盖书写、导入导出、通知等交互，也不能替代在已签名真机上的测试。

## 待执行

签名模式需要带私钥的 Apple 签名证书和包含实际设备的匹配描述文件。GitHub 未开放账单数据读取，无法核实免费余量或实际计费。

第一次真机验收建议按以下顺序进行。

1. iPhone 17 和 iPad 分别建笔记，切换四类纸张及三所大学。检查横竖屏、分栏、放大后的笔迹和图片对齐。
2. Pencil 连写、手掌接触、手指及兼容触控笔输入，验证套索、撤销、重做、缩放、键盘与小橘拖动互不干扰。
3. 导入扫描件、相册图片、Word、PowerPoint、TXT、长 PDF。确认页码、裁切、整份插入、标签回链，在飞行模式下重开应用。
4. 暂停、锁屏、恢复、切换书桌和专注空间。检查学习任务、学科、资料、跨日计时、通知与六小时庆祝。
5. 用真实阅读器打开各导出格式。测试本机文件、相册和网盘扩展。先备份测试库，再在另一台测试设备验证 .taoxue 引用和 .taobackup 全量恢复。

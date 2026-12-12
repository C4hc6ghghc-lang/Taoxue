# 涛学 · Taoxue

iPhone 与 iPad 的原生离线学习工程，部署目标为 iOS / iPadOS 17.0 及以上。入口是 `Taoxue.xcodeproj` 的共享方案 `Taoxue`。不需要 CocoaPods、第三方服务密钥或付费 AI 接口。

**工程状态**　原有六阶段提交已上传至私有仓库。GitHub Actions 使用 Xcode 编译，具体产物和签名状态见对应运行的 Artifacts。[第 3 次构建](https://github.com/C4hc6ghghc-lang/Taoxue/actions/runs/48976722275) 已生成未签名的涛学 1.0 (3) IPA，iPhone 17 与 iPad Pro 13 英寸（M5）模拟器启动检查通过。[截图与验证记录](CHECKS.md) 中列有待真机验收项目。

## 无需自己的 Mac

1. 打开 [涛学构建页面](https://github.com/C4hc6ghghc-lang/Taoxue/actions/workflows/ios.yml)，确认使用默认分支。
2. 构建模式 `unsigned` 不读取签名材料，`signed` 要求完整配置，`auto` 在三项签名 Secret 齐全时使用签名构建，否则生成未签名包。证书无效或不匹配会导致签名失败。
3. 在个人或组织的 **Billing and licensing** 核对 Actions 余量并设置超额停止使用。私有仓库的标准 macOS Runner 也会消耗额度。工作流不会查询账户账单或承诺零费用。
4. 在仓库的 Actions → **Taoxue iOS IPA** → Run workflow 选择默认分支和 `unsigned`，首次先检验编译。工作流只允许私有仓库默认分支，使用标准 `macos-15`，自动选择预装的较新正式版 Xcode。一个任务最长 20 分钟，推送和 PR 不自动触发。可选的 smoke 启动测试会额外编译模拟器版本并上传两台设备的截图，默认关闭以节省额度。
5. 运行成功后，在该次运行页面的 Artifacts 中下载压缩包并解压。产物保存 3 天。未签名产物 `Taoxue-unsigned.ipa` 是 arm64 真机程序包，**不能直接安装**。出现红色失败时，先查第一个 Xcode `error:` 或签名报错，修正后再运行以节省额度。

## 构建可安装版本

此流程使用 Development 或 Ad Hoc 描述文件，适用于描述文件中已登记的测试设备。要在 iPhone 和 iPad 上都安装，请确保两台设备均已登记。签名依赖可用的 Apple 开发者签名身份、证书对应的私钥及有效描述文件。GitHub Runner 不会替用户注册设备、签发证书或提供 Apple 会员资格。

在仓库 Settings → Secrets and variables → Actions 配置下表。不要把私钥、证书内容、口令或描述文件发到聊天、代码或日志中。Base64 是编码，不是加密。

|位置|名称|内容|
|---|---|---|
|Variables|BUNDLE_ID|描述文件对应的显式 App ID 部分，例如 com.yourname.taoxue，不含团队前缀。工程默认值 com.taoxue.study 可替换|
|Secrets|P12_BASE64|带私钥的 Apple 签名身份 .p12 文件的 Base64|
|Secrets|P12_PASSWORD|导出 .p12 时设置的密码|
|Secrets|PROFILE_BASE64|匹配的 .mobileprovision 文件的 Base64|

Windows PowerShell 可在自己的可信电脑上分别执行以下命令，逐项粘贴到相应 Secret，随后清空剪贴板。

```powershell
[Convert]::ToBase64String([IO.File]::ReadAllBytes((Resolve-Path -LiteralPath '.\signing.p12').Path)) | Set-Clipboard
[Convert]::ToBase64String([IO.File]::ReadAllBytes((Resolve-Path -LiteralPath '.\Taoxue.mobileprovision').Path)) | Set-Clipboard
Set-Clipboard -Value ' '
```

只对审核过的代码选择 `signed`。CI 检查设备列表、到期时间、App ID 与证书，使用临时钥匙串在 Xcode archive 阶段手动签名。随后核验 arm64、内嵌描述文件及代码签名，打包为 `Taoxue-signed.ipa`。运行结束清理临时文件。此路径不做 App Store 发布。安装仍需支持该设备及签名方式的部署工具，直接在“文件”中点开 IPA 通常不能安装。开发签名可能需要在设备上开启开发者模式。

## 使用路径

- 在书桌切换草稿纸和笔记本。新建后点封面进入，右上菜单调整纸张或导出。点底部页码进入目录，可改标题、打书签、排序、删除和转入笔记。重排时按页面身份保留当前页。
- 滑动工具条选择钢笔、中性笔、铅笔、荧光笔、橡皮、套索、框选缩放、对象或手形移动。点色点改笔宽、颜色及仅 Pencil 模式。套索使用 PencilKit 原生操作菜单，框选完整笔迹后可独立缩放。手形模式单指移动，书写时双指平移与缩放。
- 点文字工具在纸上输入，键盘工具条可撤销、重做或进入排版。对象模式点选文字或图片后可拖动、缩放、旋转和删除。文本样式按文本框应用。标签在手形或对象模式点开。
- 在资料库导入、扫描、编辑分类与标签。书写时打开资料库，可插标签、整页、局部或整份。整份按页引用，插入当前页后，以页码换页。iPad 常规宽度可在旁栏阅读。PDFKit 负责 PDF，图片和扫描件可作为分页资料。Office 用本地 WebKit 打印转换，文本用系统打印排版。系统转换失败时保留原文件、Quick Look 预览与资料标签。无法保证所有 Office 文件和其他系统格式都可按页裁切。加密文件需先由所有者在原应用解锁。
- 导出 PDF、PNG、JPEG、Word、TXT 或可编辑 .taoxue。Word 每页是一张合成图，保留混排外观。TXT 提取页面标题、键盘文字和标签文本，不识别手写。保存到本机、iCloud、百度网盘、夸克网盘取决于“文件”或分享面板中可用的服务扩展。相册使用单独的保存命令。
- 书桌右上角导出完整 .taobackup。换机后从独立资料库的文件入口选择备份并确认替换。导入 .taoxue 仅合并一本笔记和相关资料，重新分配引用 ID。备份包含个人资料，需自行妥善保管。校验和检测意外损坏，不是加密。删除应用前务必导出。
- 专注空间先选校园。组件可拖动、双指缩放并独立显隐，右上角计时入口始终保留。时段和天气以三张校园插画配合本地预设的光照、色调与雨雪图层实现，并非每个组合一张独立插画。倒计时以北京时间 2027 年 6 月 7 日为目标。
- 计时按时间戳累计有效时段，锁屏、切换模块及重启不会另开记录。结束时可明确标记任务完成。在统计页补录或点已结束记录修改。今日总结只列记录中的事实。时间统计按设备日历分日，跨日的会话在有有效时间的各日计入一次，整周统计按会话计一次。
- 书写页菜单和专注组件菜单可以召唤小橘。锁屏提醒需在计时面板启用并授权。前台按 30 至 75 分钟随机提醒，后台预排最多 36 条本地通知，系统专注设置可影响呈现。首次超过 6 小时的动画在应用前台检查时播放。

## 实现与验证边界

- 持久化采用 Application Support 中的 Codable 原子索引和独立笔迹、图片、资料文件，没有引入 SwiftData 数据库。编辑合并写入，切页、退出编辑、导出和进入后台会请求保存。备份按块传输并校验 CRC。测试使用独立临时目录。
- 运行 `bash ci/core.sh` 可检查全部 Swift 文件语法并编译与运行 Foundation 核心逻辑测试。参见 [验证记录](CHECKS.md)。
- 在 iPhone 17 和 iPad 上仍需实际检查 Pencil 压感、防误触、手势冲突、旋转与分栏、外接键盘、扫描和大教材、Office 分页、网盘分享、锁屏通知、图像清晰度、连续使用发热、图表以及备份换机。当前未承诺达到特定帧率或商用验收标准。
- 实物方格纸和三校草稿纸照片尚未取得，模板依照文字描述排版，无法确认同款。校徽和插画的来源及使用条件见 [素材说明](ART.md)。

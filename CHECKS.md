# 本次开发验证范围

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

# Inputscape 3

一款本地优先的 macOS 输入节奏记录工具。查看一天的输入高峰、最长连续活跃时间和每周变化。

## 在 Mac 上运行

需要 macOS 14 或以上版本和带 Swift 5.9+ 的 Xcode 工具链。无第三方 Swift 依赖。

```sh
scripts/swift-test.sh
scripts/build-app.sh
```

启动后点击「开始记录」，按系统提示授权「输入监控」，必要时重新启动应用。默认使用临时签名，重新构建可能需要重新授权。可通过 INPUTSCAPE_SIGN_ID 指定本机签名身份。关闭窗口后统计会继续，点击菜单栏状态即可再次打开。使用 ⌘Q 退出。

建议首次在 Mac 上检查授权拒绝、启用、键鼠计数、暂停后计数不变、退出后重新打开、导出及清空。只在测试账户中验证删除。

## 离线演示与开发

直接打开 [仪表盘](Sources/Inputscape/dashboard.html) 即可浏览模拟数据。普通浏览器页面无法读取真实输入记录。也可用 Swift 在 Linux 或 macOS 生成单文件演示。

```sh
swift build -j 4
.build/debug/Inputscape --demo > .build/demo.html
scripts/swift-test.sh
python3 scripts/check-dashboard.py
```

最后一项检查需要 Python Playwright 和 Chromium。演示默认选中昨天，点击周柱或日期可切换。顶部显示活跃分钟、最长连续活跃分钟、键盘次数与点击数。活跃分钟只表示该分钟发生过输入，无法衡量注意力或疲劳。

## 数据边界

- Pulse 按 UNIX 分钟汇总 8 类操作。Desktop 通过只读 CGEventTap 统计当前会话，不保存文字、原始键码、事件序列、坐标或前台应用。组合键优先于分区。左右区按 ANSI 键位估算，不识别实际手指。
- 数据文件在 `~/Library/Application Support/Inputscape/v3/minutes.json`。每 5 秒有变更时原子重写，退出时保存。突发断电可能丢失最后几秒。历史按当前时区展示。文件与导出均为明文，请妥善保管。
- 新版从空白记录开始。不会读取、迁移或删除旧版 SQLite。清空只删除新版记录，已导出的文件不受影响。没有逐键热图、私有触控板接口、手势压力或输入法分析。
- 旧版设计文档、历史测试及实现以 Git 提交 774aeb2 为准。新版入口为 Sources/Inputscape/main.swift，桌面集成在 Desktop.swift，统计在 Sources/Pulse，界面与演示共享 dashboard.html。

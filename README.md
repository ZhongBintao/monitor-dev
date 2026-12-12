# Inputscape 4

面向 macOS 14+ 的本地输入分析工具。界面采用 SwiftUI、AppKit 和 Swift Charts，数据存储使用系统 SQLite。无网页运行时或第三方 Swift 包。

## 运行

使用 Xcode 16 或更新版本的工具链。

```sh
scripts/swift-test.sh
scripts/build-app.sh
```

构建脚本默认临时签名，设置 INPUTSCAPE_SIGN_ID 可指定本机签名身份。重新签名可能需要重新授权。使用 --no-open 仅打包。可用以下命令启动独立演示或保存窗口截图，两者都只用模拟数据，无需输入监控权限。

```sh
swift run Inputscape --demo
swift run Inputscape --snapshot /tmp/Inputscape.png
```

Linux 可用 Swift 和 libsqlite3-dev 执行 swift test，原生界面需要 macOS。GitHub Actions 在 macOS 上测试、打包签名并渲染演示窗口，截图保存在构建产物 Inputscape-native-preview。

## 使用与隐私

- 默认暂停。点击「开始记录」后允许系统的输入监控权限，必要时重启。关闭窗口后仍可从菜单栏返回，退出应用会保存并停止记录。
- 日览按自然分钟统计，连续活跃要求每分钟都有输入。滚动间隔小于 450 毫秒合并计次。点击和滚动不区分触控板与鼠标。未启用私有触控板框架、手势、压力或空间热图。
- 键盘按 MacBook US ANSI 78 键布局显示，热度按所选范围的最高次数进行对数分档，悬停可看次数。物理键位按 UTC 小时聚合，以桶起点对应的本地时间归属日期和时段。非整小时偏移时区的边界可能与分钟统计略有差异。统计所有键盘，忽略连发。Touch ID、媒体键及安全输入期间的部分事件可能无法获取。
- 趋势覆盖截至所选日期的 28 天，含零记录日。比较最近两个七天窗口。工作日按周一至周五计算。专注计时独立于输入采集，轮数只在本次运行有效。
- 每 5 秒事务写入有变化的分钟和小时，退出时保存。本机文件位于 ~/Library/Application Support/Inputscape/v4/activity.sqlite。首次启动会导入 v3/minutes.json 的分钟分类，不补造历史键位。旧版 SQLite 不导入。清空只删除当前数据库记录，不会重新导入旧文件。
- 不保存输入文本、按键顺序、应用名称或屏幕坐标。SQLite 和 JSON 导出均为明文，导出包含 minutes 和 hourlyKeys，请妥善保管。
- 真实授权、左右修饰键、睡眠唤醒、暂停和真机键鼠计数需要在 Mac 上核对。演示截图不验证系统输入采集。

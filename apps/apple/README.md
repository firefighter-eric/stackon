# Stackon 原生客户端

同一个 SwiftUI 工程支持 iPadOS 17、iOS 17 和 macOS 14 及以上。工程面向 arm64，包括 Apple 芯片 Mac 上的 iOS 模拟器。应用直接链接 Rust 静态库，牌桌、筹码、牌背和标志随应用打包。安装后不用运行 Web 服务。

## 在牌桌上用

1. 平放 iPad，在开局页直接选 2–6 人，首次默认两人和「实体牌」。在名单里逐行改名字和个人筹码，或在「统一起始筹码」选择 500、1,000、2,000 或自定金额。统一设置覆盖了不同金额时，可以点「恢复个人筹码」撤回。同一开局页临时减少人数、再加回来，会恢复隐藏的座位。
2. 点名单里的位置按钮指定庄家，点行尾菜单换座、转向或移除座位。双人时庄家兼小盲，翻牌前先行动，翻牌后大盲先行动。三人以上，庄家左手依次为小盲、大盲。开局页会根据盲注与筹码预告第一位行动者。
3. 开局自动扣盲。当前座位亮起，可点按或朝桌心推绿色按钮过牌、跟注。点筹码堆或「加注」编辑本轮目标。全下需要再确认。
4. 实体牌按提示发牌，摊牌时逐池选择赢家。多人选中表示平分。电子牌按住牌背才可看自己的牌，松手、滑出或切换应用都会盖回。先用手挡住显示区域，同一块屏幕无法验证玩家身份。
5. 确认派彩后，点「下一手」才轮庄。同一手内翻牌、转牌、河牌不换庄。补码、换位、暂停或调整盲注请打开左上角菜单。余下不足两人有筹码时，应用会先提示补码。
6. 点开局右上角的「？」或牌桌菜单中的「帮助」，直接查看由大到小的十组示例牌。iPad 横屏先读左列再读右列，竖屏从上到下看。底部有「玩法说明」和「历史牌局」，开桌后还可以看「本桌记录」。
7. 「结束本桌」后，整桌结算和每手记录保存在「历史牌局」。确认再开一桌后也可以回看。进行中的手牌若作废，退回本手投入。

## 音效

开局页左上角的喇叭可以开关音效。牌局中打开左上角菜单，点「试听筹码声」就能检查声音，不影响当前手。看底牌、恢复牌局和操作失败时不会播放动作音效。

iPad 和 iPhone 使用媒体音量，可以与音乐一起播放。即使设备处于静音模式，开启音效时也可能出声。需要安静时请关闭游戏内音效。若试听没有声音，请检查媒体音量以及声音是否送到了耳机或其他设备。

## 构建

需要带 Swift 6 的 Xcode、稳定版 Rust 和 Cargo。下方命令从仓库根目录运行。首次构建需要下载 Rust 编译目标和锁定的 crate 依赖。

```sh
rustup target add aarch64-apple-ios aarch64-apple-ios-sim
open apps/apple/Stackon.xcodeproj
```

在 Xcode 选择 `Stackon` 方案，选择 Mac、iPad 模拟器或自己的设备。真机需要在 Signing & Capabilities 选择自己的开发团队，按需换成可用的 Bundle Identifier。团队标识、配对信息与签名文件留在本机。升级已装应用时保留原团队和 Bundle Identifier。

使用 Xcode 27 和 iPadOS 27 或更高版本，可在 Device Hub 选择「＋ → Pair Nearby Device」，然后在 iPad 的「设置 → 隐私与安全性 → 开发者模式」选择同一局域网里的 Mac 并按提示配对。旧版首次连接请用数据线，在设备上确认信任。参见 [Apple 的设备配对说明](https://developer.apple.com/documentation/xcode/managing-your-simulated-and-physical-devices-in-device-hub/)。

开发签名只供注册的设备使用。证书或描述文件过期时可能需要重新签名安装。无需将应用提交 App Store。更多信息见 [Apple 开发描述文件](https://developer.apple.com/help/glossary/development-provisioning-profile/)。

## 本地检查

```sh
sh tests/apple.sh

xcodebuild -project apps/apple/Stackon.xcodeproj -scheme Stackon \
  -configuration Release -destination 'generic/platform=iOS' \
  CODE_SIGNING_ALLOWED=NO build

xcodebuild -project apps/apple/Stackon.xcodeproj -scheme Stackon \
  -configuration Debug -destination 'generic/platform=iOS Simulator' build

xcodebuild -project apps/apple/Stackon.xcodeproj -scheme Stackon \
  -configuration Release -destination 'platform=macOS,arch=arm64' build
```

第一条脚本在临时目录创建测试牌桌，用 Swift 直接链接正式 Rust 库，涵盖手牌、收池、盲位、隐私和存储错误。无签名构建只验证编译与打包。Xcode 的 `Build Rust kernel` 步骤按平台选目标三元组，在 DerivedData 内独立编译。原生开发无需 Node.js。

## 本机存档

应用在自己的 Application Support 目录下原子写入 `Stackon/table-v1.json`。结束本桌后可立即查到记录。再开一桌时先将公开记录写入同级的 `table-v1.json.history/` 目录，写入失败会保留原桌以便重试。iOS 使用完整文件保护。

电子牌模式需要保存当前手的洗牌顺序才能恢复。历史记录只保留公开的牌面信息，不含完整牌序、未亮出的底牌或正在看牌的状态。牌局只在该客户端恢复，卸载应用会丢失本机记录。

<img align="right" src="apps/chips/public/icon-192.png" width="88" alt="Stackon 金色黑桃标志">

# Stackon

把平板放在桌子中间，2–6 个人可以在同一块屏幕上玩无限注德州扑克。每个座位的余额、底牌和按钮都朝向玩家。应用使用虚拟筹码，不需要登录、服务器或支付。

- **实体牌**是默认模式。大家自己发牌和比牌，Stackon 负责盲注、行动顺序、合法下注、退回未跟注金额、分池和派彩。摊牌时按池选人，多选即平分。
- **电子牌**会自动发牌和比牌。用手挡住看牌区，按住牌背看自己的牌，松手盖回。确认摊牌后会公开尚未弃牌的底牌。同屏无法验证伸手的人是谁，适合彼此信任的玩家。

## 选择客户端

| 平台 | 入口 |
| --- | --- |
| iPad、iPhone、Apple 芯片 Mac | [原生 SwiftUI 应用](apps/apple/README.md)，内置规则和桌面素材，安装后可直接离线开桌 |
| Windows、Linux、macOS、移动浏览器 | 下方的 Web 应用，WebAssembly 在浏览器本地执行同一套规则 |

每台设备各自保存牌局。Web 和原生应用之间不自动同步。跨端架构和后续自博弈接口见[架构说明](docs/architecture.md)。

## Web 本地运行

使用 Node.js 24 或更新的 LTS 版本、npm 和支持 Rust 2024 edition 的稳定版 Rust 工具链。第一次运行先安装 WebAssembly 编译目标和项目依赖。

```sh
rustup target add wasm32-unknown-unknown
npm ci
npm run dev
```

打开终端打印的本地地址。修改 Rust 源码后重新运行 `npm run engine` 并刷新。生产构建和本机预览用以下命令。

```sh
npm run build
npm run preview
```

构建产物位于 `apps/chips/dist/`。若要在同一受信任局域网内的平板上试用，可用 `npm run preview -- --host 0.0.0.0`，在平板上打开终端显示的 Network 地址。这个选项会让局域网内其他设备也能打开预览，测试结束后按 Ctrl+C 停止。

**存档和离线使用**。牌桌在每一步通过 IndexedDB 保存到当前站点。开发与预览端口、不同设备、不同浏览器之间不共享存档。清除站点数据会清除进度。生产构建中的 Service Worker 需要 HTTPS 或本机 localhost 环境。普通 HTTP 局域网地址适合在线试用，不能保证离线重开。打开牌桌菜单查看缓存状态。

## 牌桌操作

1. 选择人数和发牌模式。Apple 端开局页直接列出每人的名字和筹码，点位置按钮指定庄家，行尾菜单可换位或转向。Web 端点座位铭牌来设置。每人默认起始 1,000，小盲 5、大盲 10。
2. 当前座位亮起时，点按或向中央推入跟注按钮。点筹码堆可选择加注目标。若本轮已经投了 10，加到 60 只扣 50。
3. 实体牌模式按提示发公共牌再确认。新牌已发或已亮牌时不能撤回之前的下注。右上角可撤销仍可回退的动作。
4. 结算后可以补码、换位、调整盲注或结束整桌。左上角菜单可查牌局记录。
5. 在牌桌菜单里打开「音效」，点「试听筹码声」即可试音。过牌是两下轻敲，跟注、加注和全下分别用不同的筹码声。看底牌和恢复存档时保持安静。

参见[设计与验收场景](docs/chip-table.md)，包括边池、短码全下和零头分配算例。

## 代码结构

| 路径 | 职责 |
| --- | --- |
| `apps/chips/` | React、TypeScript 和 Vite 共享牌桌，管理座位、整桌历史、交互和存储 |
| `apps/apple/` | SwiftUI 共享牌桌，处理触摸、座位方向、看牌遮挡与本机存档 |
| `crates/ledger/` | 整数筹码分层、退回差额、获奖资格和平分零头 |
| `crates/holdem/` | 可复现的单手状态机，处理行动、轮次、盲注、加注权限和结算 |
| `crates/cards/` | 七张取五张、比较牌型和踢脚牌 |
| `bindings/web/` | Rust 与浏览器之间的 WebAssembly 接口 |
| `bindings/apple/` | 将相同的 Rust 引擎编译成静态库，通过 C 接口提供给 Swift |
| `tests/` | 通过 WebAssembly 和原生接口测试整手回放、边界条件和筹码守恒 |

核心以起始筹码、盲注、庄位、可选牌序和动作记录恢复牌局。实体牌模式无需伪造任何隐藏牌。电子牌模式的当前手牌序保存在本机，常规桌面只展示公共信息，按住看牌时单独读取对应玩家的手牌。UI、存储和随机数都在核心外部。

实体牌局只记录了下注过程，没有完整牌面，不适合作为完整训练牌谱。仓库目前没有训练模型或联网房间。

Apple 和 Web 共用 `apps/chips/public/sounds/` 下的 12 段离线音效。需要调整音色时，编辑合成脚本后运行 `node scripts/table-sounds.mjs`，再重建客户端。

## 验证

```sh
cargo fmt --all -- --check
cargo clippy --workspace --all-targets --locked -- -D warnings
npm test
npm run build
```

Rust 单元测试枚举所有 2,598,960 种五张牌组合。接口测试用固定种子模拟 2,000 手，逐步对比两种模式的可用操作、余额和分池。在 Apple 芯片 Mac 上另运行 `sh tests/apple.sh`，验证 Swift 接口、筹码、亮牌、撤销、存档和异常恢复。

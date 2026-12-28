import SwiftUI

/// The same leather tray serves a player at any edge of a shared table.
/// Measure once in the player's coordinate space and scroll if it doesn't fit.
struct TableSheet: View {
  let store: TableStore
  let panel: Panel?
  @State private var contentHeight: CGFloat = 300
  @State private var selected: TableRecord?

  private var title: String {
    switch panel {
    case .between: "补码与换位"
    case .menu: "第 \(store.number) 手 · " + (store.config.digital ? "电子牌" : "实体牌")
    case .bet: store.game?.high == 0 ? "下注" : "加注"
    case .undo: "撤销操作"
    case .show: "摊牌比牌"
    case .settle:
      store.game?.phase == .complete
        ? "结算明细" : (store.game?.winners.isEmpty == true ? "选择赢家" : "派彩确认")
    case .allInCall: "全下跟注"
    case .fold: "确认弃牌"
    case .help: "牌型大小"
    case .history: "本桌记录"
    case .archives: selected == nil ? "历史牌局" : "牌局详情"
    case .instructions: "玩法说明"
    case .end: store.game?.phase == .complete ? "结束本桌" : "作废本手并结束"
    case .reset: "再开一桌"
    case nil: "本桌结算 · \(store.number) 手"
    }
  }
  private var wide: Bool {
    switch panel {
    case .history, .archives, .instructions, .between, .settle, nil: true
    default: false
    }
  }

  var body: some View {
    GeometryReader { proxy in
      let sideways = abs(store.angle).truncatingRemainder(dividingBy: 180) == 90
      let width = sideways ? proxy.size.height : proxy.size.width
      let height = sideways ? proxy.size.width : proxy.size.height
      let pad: CGFloat = width < 480 ? 15 : 25
      let guideWidth: CGFloat = width >= 720 && width > height ? 1140 : 620
      let limit: CGFloat = panel == .help ? guideWidth : wide ? 570 : 430
      let sheetWidth = min(limit, max(220, width - 24))
      let available = max(56, height - (panel == .help ? 184 : 128))
      let shape = RoundedRectangle(cornerRadius: 25, style: .continuous)
      VStack(spacing: 10) {
        ZStack(alignment: .trailing) {
          Text(title).font(TableTheme.font(width < 420 ? 20 : 25))
            .foregroundStyle(TableTheme.gold)
            .lineLimit(1).minimumScaleFactor(0.7)
            .padding(.horizontal, 43)
            .frame(maxWidth: .infinity, minHeight: 44)
            .accessibilityAddTraits(.isHeader)
          if panel == .instructions || panel == .history || panel == .archives {
            Button {
              if selected != nil { selected = nil } else { store.open(.help) }
            } label: {
              BrassIcon(symbol: "chevron.left", diameter: 44)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(selected != nil ? "返回历史牌局" : "返回帮助")
            .frame(maxWidth: .infinity, alignment: .leading)
          }
          if panel != nil {
            Button {
              store.close()
            } label: {
              BrassIcon(symbol: "xmark", diameter: 44)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("关闭")
            .keyboardShortcut(.cancelAction)
          }
        }
        .shadow(color: .black, radius: 2, y: 2)
        Inlay()
        ScrollView {
          VStack(spacing: 13) {
            bodyContent(width: sheetWidth - 2 * pad - 6, height: available - 12)
          }
          .frame(maxWidth: .infinity)
          .padding(.horizontal, 3)
          .padding(.vertical, 6)
          .onGeometryChange(for: CGFloat.self) {
            ceil($0.size.height)
          } action: {
            contentHeight = $0
          }
        }
        .frame(height: max(56, min(contentHeight, available)))
        .id(selected?.id)
        .scrollBounceBehavior(.basedOnSize)
        .scrollDismissesKeyboard(.interactively)
        if panel == .help { helpLinks }
      }
      .padding(.horizontal, pad)
      .padding(.vertical, 15)
      .frame(width: sheetWidth)
      .background {
        TableArt("hide", tiled: true)
          .overlay(
            LinearGradient(
              colors: [.black.opacity(0.38), .black.opacity(0.58)], startPoint: .top,
              endPoint: .bottom)
          )
          .clipShape(shape)
          .overlay { shape.strokeBorder(.black.opacity(0.6), lineWidth: 9) }
          .overlay { shape.strokeBorder(TableTheme.rim, lineWidth: 4) }
          .overlay {
            shape.inset(by: 8).strokeBorder(
              TableTheme.brass.opacity(0.52), style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
          }
          .shadow(color: .black.opacity(0.85), radius: 19, y: 8)
      }
      .rotationEffect(.degrees(store.angle))
      .position(x: proxy.size.width / 2, y: proxy.size.height / 2)
    }
    .buttonStyle(EnamelButtonStyle(.leather))
    #if os(iOS)
      .toolbar {
        ToolbarItemGroup(placement: .keyboard) {
          Spacer()
          Button("完成") {
            UIApplication.shared.sendAction(
              #selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
          }.buttonStyle(.plain)
        }
      }
    #endif
  }

  @ViewBuilder private func bodyContent(width: CGFloat, height: CGFloat) -> some View {
    switch panel {
    case .between: SettingsEditor(store: store)
    case .bet:
      if let g = store.game, let t = g.turn { BetEditor(store: store, game: g, turn: t) }
    case .settle:
      if let g = store.game, let split = g.pots { Settlement(store: store, game: g, split: split) }
    case .menu:
      if store.game?.phase == .complete {
        Button("补码、换位与盲注") { store.open(.between) }.buttonStyle(EnamelButtonStyle(.amber))
      }
      Button("帮助") { store.open(.help) }
      HStack {
        Button(store.config.sound ? "音效　开" : "音效　关") { store.sound() }
        Button("试听筹码声") { store.previewSound(store.config.sound) }
          .disabled(!store.config.sound)
      }
      Button(store.game?.phase == .complete ? "结束本桌" : "作废本手并结束") { store.open(.end) }
        .buttonStyle(EnamelButtonStyle(.red))
      Text("本机自动保存　·　仅限虚拟筹码").font(.footnote)
    case .help: Rankings(width: width, height: height)
    case .undo:
      Text("点选要撤销到的操作。该步及之后的动作都会退回。")
        .font(.subheadline).fixedSize(horizontal: false, vertical: true)
      let entries = store.undoEntries
      ForEach(entries.indices, id: \.self) { i in
        Button("撤销 \(i+1) 步　\(entries[i])") { store.rewind(i + 1) }
      }
    case .fold, .allInCall:
      if let turn = store.game?.turn {
        let name = store.config.players[turn.seat].name
        if panel == .fold {
          confirm("\(name) 将放弃本手，已投筹码留在池中。", "确认弃牌") {
            store.perform(.fold(turn.seat))
          }
        } else {
          confirm("\(name) 将用余下的 \(fmt(turn.call)) 筹码跟注。", "确认全下") {
            store.perform(.call(turn.seat))
          }
        }
      }
    case .show:
      confirm("所有仍在本手的玩家将公开底牌。亮牌后无法撤回。", "亮牌比牌", danger: false) {
        store.perform(.show)
      }
    case .end:
      confirm(
        store.game?.phase == .complete ? "结算所有玩家的余额，结束后无法撤销派彩。" : "退回本手全部投入，再按上一手的余额结算整桌。", "确认结束"
      ) { store.finish() }
    case .reset:
      confirm("以后可从「帮助」里的「历史牌局」查看本桌结算和每手记录。新桌沿用玩家名和桌面设置。", "确认重开", danger: false) { store.reset() }
    case .instructions:
      ComparisonRules()
      Inlay()
      instructions
    case .archives:
      if let record = selected {
        Text(record.caption).font(.subheadline).foregroundStyle(TableTheme.gold)
        Ledger(current: record.players, left: record.left)
        Inlay()
        HandLog(entries: record.log)
      } else {
        ArchiveList(store: store, selected: $selected)
      }
    case .history, nil:
      Ledger(current: store.config.players, left: store.left, game: store.game)
      if panel == .history {
        Inlay()
        HandLog(entries: store.history)
      } else {
        Button("帮助") { store.open(.help) }
        Button("再开一桌") { store.open(.reset) }.buttonStyle(EnamelButtonStyle(.amber))
      }
    }
  }
  private var helpLinks: some View {
    HStack(spacing: 10) {
      Button("玩法说明") { store.open(.instructions) }
      if store.game != nil || store.closed {
        Button("本桌记录") { store.open(.history) }
      }
      Button("历史牌局") { store.open(.archives) }
    }.frame(maxWidth: 510)
  }

  private var instructions: some View {
    VStack(alignment: .leading, spacing: 14) {
      tip("person.2.fill", "选择 2–6 人，直接改名字和筹码。点盲位换庄，点每行的菜单换座或转向。")
      tip("arrow.triangle.2.circlepath", "双人时庄家下小盲，翻牌前先行动，翻牌后大盲先行动。三人以上庄家左手依次是小盲、大盲。每打完一手才轮庄。")
      tip("suit.spade.fill", "实体牌由大家自己发。按提示发出公共牌，再点「已发牌」。摊牌后按池点选赢家，多人可平分。")
      tip("hand.draw.fill", "亮起的座位行动。点按或向桌心推入绿色按钮跟注、过牌。点筹码选择本轮下注总额，已投的部分会抵扣。")
      tip("eye.slash.fill", "电子牌请先遮住自己的看牌区，再按住牌背，松手盖回。同屏无法验证玩家身份。")
      tip("arrow.uturn.backward", "右上角可撤销。发牌或摊牌后不能撤回之前的动作。每手结算后可补码、换位或结束。")
    }.fixedSize(horizontal: false, vertical: true)
  }
  private func tip(_ icon: String, _ label: String) -> some View {
    HStack(alignment: .top, spacing: 12) {
      Image(systemName: icon).foregroundStyle(TableTheme.gold).frame(width: 24)
      Text(label).lineSpacing(4)
    }
  }

  private func confirm(
    _ message: String, _ label: String, danger: Bool = true, action: @escaping () -> Void
  ) -> some View {
    VStack(spacing: 18) {
      Text(message).lineSpacing(4).multilineTextAlignment(.center).fixedSize(
        horizontal: false, vertical: true)
      HStack(spacing: 12) {
        Button("取消") { store.close() }
        Button(label, action: action).buttonStyle(EnamelButtonStyle(danger ? .red : .green))
      }
    }.padding(.top, 6)
  }
}

struct Inlay: View {
  var body: some View {
    Rectangle().fill(TableTheme.rim).frame(height: 2).opacity(0.7)
  }
}

private struct Ledger: View {
  let current: [Player]
  let left: [Player]
  var game: GameView?
  var body: some View {
    Grid(horizontalSpacing: 9, verticalSpacing: 12) {
      GridRow {
        Text("玩家").frame(maxWidth: .infinity, alignment: .leading).gridColumnAlignment(.leading)
        Text("累计入桌").frame(maxWidth: .infinity, alignment: .trailing).gridColumnAlignment(.trailing)
        Text("余额").frame(maxWidth: .infinity, alignment: .trailing).gridColumnAlignment(.trailing)
        Text("净变化").frame(maxWidth: .infinity, alignment: .trailing).gridColumnAlignment(.trailing)
      }.font(.system(size: 15, weight: .bold)).foregroundStyle(TableTheme.gold)
      let all = current + left
      ForEach(all.indices, id: \.self) { i in
        let p = all[i]
        let stack =
          (i < current.count && p.seated ? game?.players[i].stack : nil) ?? p.balance
        let change = stack - p.buy
        GridRow {
          Text(p.name + (i >= current.count ? " · 离" : "")).lineLimit(2)
          Text(fmt(p.buy))
          Text(fmt(stack))
          Text((change > 0 ? "+" : "") + fmt(change)).foregroundStyle(
            change >= 0 ? TableTheme.gold : Color.orange)
        }
      }
    }.lineLimit(1).minimumScaleFactor(0.54).monospacedDigit()
  }
}

import SwiftUI

struct BetEditor: View {
  let store: TableStore
  let game: GameView
  let turn: Choices
  @State private var target: Int
  @State private var confirm = false
  private let amounts = [5, 10, 25, 100]

  init(store: TableStore, game: GameView, turn: Choices) {
    self.store = store
    self.game = game
    self.turn = turn
    _target = State(initialValue: min(turn.min, turn.max))
  }
  private var low: Int { min(turn.min, turn.max) }
  private var valid: Bool { turn.block == nil && (low...turn.max).contains(target) }
  private var all: Bool { target == turn.max }
  private var hint: String {
    if let reason = turn.block { return reason }
    if !valid { return "请输入 \(fmt(low)) 到 \(fmt(turn.max)) 之间的整数" }
    if confirm { return "将投入全部剩余筹码，请再次确认。" }
    let old = game.players[turn.seat].round
    return "已投 \(fmt(old))　再投 \(fmt(target-old))　余 \(fmt(turn.max-target))"
  }
  private var label: String {
    if confirm { return "确认全下" }
    return (all ? "全下到 " : game.high == 0 ? "下注 " : "加到 ") + fmt(target)
  }
  var body: some View {
    Text(store.config.players[turn.seat].name + " · 本轮目标")
      .font(TableTheme.font(19)).lineLimit(1)
    HStack(spacing: 16) {
      stepper(-1)
      AmountField(
        title: "本轮目标", value: Binding(get: { target }, set: update), digits: 13, large: true)
      stepper(1)
    }
    if turn.max > low {
      Slider(
        value: Binding(
          get: { Double(min(turn.max, max(low, target))) }, set: { update(Int($0.rounded())) }),
        in: Double(low)...Double(turn.max), step: 1
      )
      .accessibilityLabel("调整目标")
    }
    HStack(spacing: 6) {
      ForEach(amounts.indices, id: \.self) { i in
        let amount = amounts[i]
        let disabled = target + amount > turn.max
        Button {
          update(target + amount)
          store.selectChip()
        } label: {
          TableArt("chip-\(i)").aspectRatio(1, contentMode: .fit)
            .overlay {
              Text(verbatim: String(amount)).font(.custom("Georgia-Bold", fixedSize: 19))
                .foregroundStyle(.white)
                .shadow(color: .black, radius: 2, y: 1)
            }
            .frame(maxWidth: 74)
            .contentShape(Circle())
            .shadow(color: .black, radius: 4, y: 4)
        }
        .accessibilityLabel("再加 \(amount)")
        .buttonStyle(.plain)
        .opacity(disabled ? 0.38 : 1)
        .disabled(disabled)
      }
    }
    HStack {
      Button("最小 " + fmt(low)) { update(low) }
      Button("全下 " + fmt(turn.max)) { update(turn.max) }
    }
    Text(hint).font(.callout).multilineTextAlignment(.center).foregroundStyle(
      valid && !confirm ? TableTheme.ivory : .orange
    )
    .fixedSize(horizontal: false, vertical: true).monospacedDigit()
    Button(label) {
      guard valid else { return }
      if all && !confirm {
        confirm = true
        return
      }
      store.perform(.raise(turn.seat, to: target))
    }
    .buttonStyle(EnamelButtonStyle(confirm ? .red : .amber, height: 52))
    .disabled(!valid)
  }
  private func stepper(_ delta: Int) -> some View {
    let disabled = delta < 0 ? target <= low : target >= turn.max
    return Button {
      update(target + delta)
    } label: {
      BrassIcon(symbol: delta < 0 ? "minus" : "plus", diameter: 46)
    }
    .buttonStyle(.plain).disabled(disabled).opacity(disabled ? 0.4 : 1)
    .accessibilityLabel(delta < 0 ? "减一" : "加一")
  }
  private func update(_ number: Int) {
    confirm = false
    target = number
  }
}

struct Settlement: View {
  let store: TableStore
  let game: GameView
  let split: Split
  @State private var picks: [[Int]]

  init(store: TableStore, game: GameView, split: Split) {
    self.store = store
    self.game = game
    self.split = split
    let automatic = split.pots.map { $0.eligible.count == 1 ? $0.eligible : [] }
    _picks = State(initialValue: game.winners.isEmpty ? automatic : game.winners)
  }
  private var done: Bool { game.phase == .complete }
  private var result: GameView? {
    if done { return game }
    guard picks.allSatisfy({ !$0.isEmpty }), let hand = store.hand else { return nil }
    return try? hand.applying(.pay(picks)).replay()
  }
  @ViewBuilder var body: some View {
    let players = store.config.players
    if game.shown.contains(where: { $0 != nil }) {
      HStack(spacing: 6) {
        ForEach(game.board, id: \.self) { card in PlayingCard(value: card, width: 36) }
      }
      ForEach(players.indices, id: \.self) { i in
        if let pair = game.shown[i], let rank = game.ranks[i] {
          HStack {
            Text(players[i].name).frame(maxWidth: .infinity, alignment: .leading)
            ForEach(pair, id: \.self) { card in PlayingCard(value: card, width: 30) }
            Text(ranks[rank]).foregroundStyle(TableTheme.gold).frame(
              maxWidth: .infinity, alignment: .trailing)
          }.lineLimit(1).minimumScaleFactor(0.6)
        }
      }
      Inlay()
    }
    ForEach(split.refunds.indices, id: \.self) { i in
      if split.refunds[i] > 0 {
        Text("未跟注 · 退回 \(players[i].name) \(fmt(split.refunds[i]))").font(.subheadline)
      }
    }
    if game.winners.isEmpty {
      Text("按池点选赢家，多选即平分。零头从庄家左侧开始分配。")
        .font(.subheadline).fixedSize(horizontal: false, vertical: true)
    }
    ForEach(split.pots.indices, id: \.self) { i in
      let pot = split.pots[i]
      VStack(spacing: 10) {
        Text((i == 0 ? "主池" : "边池 \(i)") + "　" + fmt(pot.amount))
          .foregroundStyle(TableTheme.gold).font(TableTheme.font(21))
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 112), spacing: 8)], spacing: 8) {
          ForEach(pot.eligible, id: \.self) { seat in
            let picked = picks[i].contains(seat)
            if !game.winners.isEmpty || pot.eligible.count == 1 {
              Text((picked ? "✓ " : "") + players[seat].name)
                .lineLimit(1).minimumScaleFactor(0.6)
                .foregroundStyle(picked ? TableTheme.gold : TableTheme.ivory.opacity(0.6))
            } else {
              Button((picked ? "✓ " : "") + players[seat].name) {
                if picked { picks[i].removeAll { $0 == seat } } else { picks[i].append(seat) }
              }.buttonStyle(EnamelButtonStyle(picked ? .green : .leather))
                .accessibilityAddTraits(picked ? .isSelected : [])
            }
          }
        }
      }.padding(11).background(.black.opacity(0.25), in: RoundedRectangle(cornerRadius: 12))
    }
    let preview = result
    if let preview {
      Grid(horizontalSpacing: 20, verticalSpacing: 8) {
        GridRow {
          Text("玩家").gridColumnAlignment(.leading)
          Text("收池").gridColumnAlignment(.trailing)
          Text("结算后").gridColumnAlignment(.trailing)
        }.foregroundStyle(TableTheme.gold).font(.subheadline.bold())
        ForEach(players.indices, id: \.self) { i in
          if players[i].seated {
            GridRow {
              Text(players[i].name)
              Text(fmt(preview.awards[i]))
              Text(fmt(preview.players[i].stack))
            }
          }
        }
      }.lineLimit(1).minimumScaleFactor(0.55).monospacedDigit()
    }
    Button(done ? "回到桌面" : "确认派彩") {
      if done { store.close() } else { store.perform(.pay(picks)) }
    }.buttonStyle(EnamelButtonStyle(.amber, height: 49)).disabled(preview == nil)
  }
}

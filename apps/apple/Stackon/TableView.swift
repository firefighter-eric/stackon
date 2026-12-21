import SwiftUI

struct TableView: View {
  let store: TableStore
  @Environment(\.scenePhase) private var scene

  var body: some View {
    GeometryReader { proxy in
      // Keep each ForEach closure tied to a single render. A previous
      // seat can still be evaluated while a smaller table replaces it.
      let config = store.config
      let game = store.game
      let layout = TableLayout(size: proxy.size, config: config)
      ZStack {
        Capsule()
          .stroke(TableTheme.gold.opacity(0.68), lineWidth: 1.4 * layout.scale)
          .frame(width: layout.size.width * 0.80, height: layout.size.height * 0.71)
          .shadow(color: .black, radius: 1, y: 1)
          .allowsHitTesting(false)
        if let game {
          CenterPot(store: store, game: game, layout: layout)
            .disabled(store.peekSeat != nil || store.busy)
        } else {
          Opening(store: store, layout: layout)
        }
        ForEach(Array(config.players.enumerated()), id: \.element.id) { index, player in
          let spot = layout.spot(index)
          Seat(
            store: store, index: index, player: player, dealer: config.button == index,
            game: game, spot: spot, layout: layout
          )
          .id(spot.angle)
          .frame(width: spot.width, height: spot.depth, alignment: .bottom)
          .rotationEffect(.degrees(spot.angle))
          .position(spot.position)
          .zIndex(game?.turn?.seat == index ? 1 : 0)
        }
        .id(store.hand?.actions.count)
        corners(layout)
          .disabled(store.peekSeat != nil || store.busy)
          .zIndex(2)
      }
      .frame(width: layout.size.width, height: layout.size.height)
      .foregroundStyle(TableTheme.ivory)
      .buttonStyle(.plain)
      .onChange(of: proxy.size) { store.cover() }
    }
    .background { TableArt("table").ignoresSafeArea() }
    .onChange(of: scene) { store.cover() }
    .onDisappear { store.cover() }
    .onKeyPress(.escape) {
      guard store.peekSeat != nil else { return .ignored }
      store.cover()
      return .handled
    }
  }

  private func corners(_ layout: TableLayout) -> some View {
    let opening = store.game == nil
    let diameter = layout.corner
    return HStack {
      Button {
        store.open(opening ? .settings(0) : .menu)
      } label: {
        BrassIcon(symbol: "gearshape.fill", diameter: diameter)
      }
      .accessibilityLabel(opening ? "牌桌设置" : "菜单")
      Spacer()
      Button {
        store.open(opening ? .help : .undo)
      } label: {
        BrassIcon(symbol: opening ? "questionmark" : "arrow.uturn.backward", diameter: diameter)
      }
      .accessibilityLabel(opening ? "帮助" : "撤销")
      .disabled(!opening && !store.canUndo)
    }
    .padding(.horizontal, layout.cornerInset)
    .position(x: layout.size.width / 2, y: layout.cornerY)
  }
}

private struct Spot {
  let width, depth: CGFloat
  let position: CGPoint
  let angle: Double

  var side: Bool { angle == 90 || angle == 270 }
}

private struct TableLayout {
  let size: CGSize
  let count: Int
  let across: Bool
  let scale: CGFloat

  init(size: CGSize, config: Settings) {
    self.size = size
    count = config.players.count
    across =
      config.around && (count == 3 || count == 4)
      && size.width >= 740 && size.height >= 500 && size.width >= size.height * 1.1
    let baseWidth: CGFloat = size.width < size.height ? 750 : 1024
    scale = min(1.65, max(0.52, min(max(0.75, size.width / baseWidth), size.height / 768)))
  }

  var corner: CGFloat { max(44, scale * 53) }
  var cornerInset: CGFloat { max(6, size.width * 0.018) }
  var cornerY: CGFloat { corner / 2 + size.height * 0.018 }
  var compact: Bool { size.height < 560 }
  var shortLandscape: Bool { size.height < 490 && size.width > size.height }
  var actionHeight: CGFloat { max(compact ? 38 : 44, scale * 53) }

  func centerShift(for turn: Choices?) -> CGSize {
    guard let turn else { return .zero }
    let active = spot(turn.seat)
    if shortLandscape {
      return CGSize(width: active.angle == 90 ? 38 : -38, height: 0)
    }
    if active.width < 176 && size.height < 660 {
      return CGSize(width: 0, height: active.angle == 180 ? 48 : -48)
    }
    return .zero
  }

  // Clockwise from the near rail. Phones, split views and large groups
  // use two rows so each player's controls stay together.
  func spot(_ index: Int) -> Spot {
    let w = size.width
    let h = size.height
    let depth = h * 0.41
    let span = min(415 * scale, h * 0.58)
    if shortLandscape {
      let left = index < count / 2
      let columns = left ? count / 2 : count - count / 2
      let column = left ? columns - index - 1 : index - count / 2
      let top = cornerY + corner / 2 + 5
      let step = max(1, h - top - 6) / CGFloat(columns)
      let y = top + (CGFloat(column) + 0.5) * step
      return Spot(
        width: max(1, min(418 * scale, step - 4)), depth: depth,
        position: CGPoint(x: left ? depth / 2 : w - depth / 2, y: y),
        angle: left ? 90 : 270)
    }
    if across && (index == 1 || index == count - 1) {
      let left = index == 1
      return Spot(
        width: span, depth: depth,
        position: CGPoint(x: left ? depth / 2 : w - depth / 2, y: h / 2),
        angle: left ? 90 : 270)
    }
    let bottom = across ? 1 : count / 2
    let top = index >= bottom
    let columns = across ? 1 : (top ? count - bottom : bottom)
    let column = across ? 0 : (top ? index - bottom : bottom - 1 - index)
    let margin = top ? corner + cornerInset + 4 : w * 0.035
    let step = max(1, w - 2 * margin) / CGFloat(columns)
    let x = w / 2 + (CGFloat(column) - CGFloat(columns - 1) / 2) * step
    return Spot(
      width: max(1, min(418 * scale, step - 4)), depth: depth,
      position: CGPoint(x: x, y: top ? depth / 2 : h - depth / 2),
      angle: top ? 180 : 0)
  }
}

private struct Opening: View {
  let store: TableStore
  let layout: TableLayout

  var body: some View {
    let config = store.config
    let scale = layout.scale
    let width = max(1, min(380 * scale, layout.size.width * 0.90))
    let logo = width * (layout.compact ? 0.72 : 0.91)
    let preset = config.players.allSatisfy { $0.balance == config.start }
    VStack(spacing: 0) {
      TableArt("logo")
        .frame(width: logo, height: logo * 440 / 1120)
        .shadow(color: .black, radius: 3, y: 3)
        .padding(.bottom, 9 * scale)
        .accessibilityLabel("Stackon")
      segments(["2", "3", "4", "5", "6"], selection: config.players.count - 2) {
        store.setCount($0 + 2)
      }
      .padding(.bottom, 10 * scale)
      segments(["实体牌", "电子牌"], selection: config.digital ? 1 : 0) {
        store.setDigital($0 == 1)
      }
      .frame(width: width * 0.88)
      Button {
        store.open(.settings(0))
      } label: {
        HStack(spacing: 5) {
          Text(
            "盲注 \(fmt(config.small)) / \(fmt(config.big))　 起始 \(preset ? fmt(config.start) : "自定")")
          Image(systemName: "chevron.right").imageScale(.small)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.62)
        .font(TableTheme.font(max(14, 21 * scale)))
        .shadow(color: .black, radius: 1, y: 2)
        .frame(width: width, height: max(layout.compact ? 34 : 44, 47 * scale))
        .contentShape(Rectangle())
      }
      Button {
        store.start()
      } label: {
        Text("开始游戏")
          .tracking(1.6)
          .font(TableTheme.font(max(19, 33 * scale)))
          .foregroundStyle(TableTheme.bronze)
          .shadow(color: TableTheme.ivory, radius: 1, y: 1)
          .frame(width: width * 0.84, height: max(44, 74 * scale))
          .background { TableArt("gold").shadow(color: .black, radius: 4, y: 5) }
          .contentShape(Capsule())
      }
      .accessibilityIdentifier("start")
    }
    .frame(width: width)
    .offset(y: layout.compact ? 0 : -14 * scale)
  }

  private func segments(_ options: [String], selection: Int, select: @escaping (Int) -> Void)
    -> some View
  {
    let numeric = options.count == 5
    let scale = layout.scale
    return HStack(spacing: 0) {
      ForEach(options.indices, id: \.self) { index in
        let selected = selection == index
        Button {
          select(index)
        } label: {
          Text(verbatim: options[index])
            .font(
              numeric ? .custom("Georgia-Bold", fixedSize: 26 * scale) : TableTheme.font(23 * scale)
            )
            .foregroundStyle(selected ? TableTheme.bronze : TableTheme.ivory)
            .shadow(color: selected ? TableTheme.ivory : .black, radius: 1, y: 1)
            .frame(maxWidth: .infinity)
            .frame(height: max(layout.compact ? 32 : 40, (numeric ? 43 : 39) * scale))
            .background { if selected { TableTheme.selected } }
            .contentShape(Rectangle())
            .overlay(alignment: .leading) {
              if index > 0 { Rectangle().fill(TableTheme.brass).frame(width: 1) }
            }
        }
        .accessibilityLabel(numeric ? options[index] + " 人" : options[index])
        .accessibilityAddTraits(selected ? .isSelected : [])
      }
    }
    .clipShape(Capsule())
    .padding(5 * scale)
    .background { TableArt("bezel").shadow(color: .black, radius: 3, y: 3) }
  }
}

private struct Seat: View {
  let store: TableStore
  let index: Int
  let player: Player
  let dealer: Bool
  let game: GameView?
  let spot: Spot
  let layout: TableLayout

  private var current: GamePlayer? { game?.players[index] }
  private var active: Bool { game?.turn?.seat == index }
  private var scale: CGFloat { layout.scale }
  private var balance: Int { player.seated ? current?.stack ?? player.balance : player.balance }
  private var facing: Angle { .degrees(player.flipped ? 180 : 0) }
  private var panelAngle: Double {
    (spot.angle + facing.degrees).truncatingRemainder(dividingBy: 360)
  }
  private var canRaise: Bool { active && game?.turn?.block == nil }
  private var canPeek: Bool {
    guard let game, store.hand?.deck != nil,
      game.players[index].live
    else { return false }
    return game.phase == .betting || game.phase == .reveal
  }
  private var faded: Bool { !player.seated || current?.live == false }

  var body: some View {
    VStack(spacing: (layout.compact ? 3 : 6) * scale) {
      if let game, player.seated {
        contribution(game)
          .rotationEffect(facing)
      }
      supplies.rotationEffect(facing)
      Group {
        if game == nil {
          Button {
            guard store.config.players.indices.contains(index),
              store.config.players[index].id == player.id
            else { return }
            store.open(.settings(index), angle: panelAngle)
          } label: {
            plaque
          }
          .accessibilityLabel("设置" + player.name + "，" + fmt(balance))
        } else {
          plaque
        }
      }
      .rotationEffect(facing)
      if let game, let turn = game.turn, active {
        BettingButtons(
          store: store, turn: turn, stack: balance, high: game.high,
          spot: spot, height: layout.actionHeight, panelAngle: panelAngle
        )
        .rotationEffect(facing)
        .disabled(store.peekSeat != nil || store.busy)
        if let blocked = turn.block {
          Text(verbatim: blocked)
            .font(.system(size: max(11, 14 * scale), weight: .medium))
            .foregroundStyle(TableTheme.gold)
            .lineLimit(1).minimumScaleFactor(0.6)
            .rotationEffect(facing)
        }
      }
    }
    .frame(width: spot.width)
    .fixedSize(horizontal: false, vertical: true)
    .overlay(alignment: .bottom) {
      if store.peekSeat != nil {
        Button {
          store.cover()
        } label: {
          Label("盖牌", systemImage: "eye.slash")
        }
        .buttonStyle(EnamelButtonStyle(.leather, height: 44))
        .frame(width: min(spot.width, max(94, 125 * scale)))
        .rotationEffect(facing)
        .accessibilityLabel("全部盖牌")
        .simultaneousGesture(DragGesture(minimumDistance: 0).onChanged { _ in store.cover() })
      }
    }
    .padding(.bottom, 14 * scale)
  }

  @ViewBuilder
  private var supplies: some View {
    let shown = game?.shown[index]
    let cards = canPeek || shown != nil
    let card = min(max(32, 44 * scale), spot.width * 0.45)
    let space = spot.width - (cards ? card * 2.2 + 6 : 0)
    let rack = min(space, (game == nil ? 232 : cards ? 142 : 188) * scale)
    HStack(spacing: 6) {
      if balance > 0 && player.seated && rack >= 59 {
        let stacks = TableArt("rack")
          .frame(width: rack, height: rack * 0.33)
          .shadow(color: .black.opacity(0.78), radius: 4, y: 5)
          .opacity(faded ? 0.33 : 1)
        if canRaise {
          Button {
            store.open(.bet, angle: panelAngle)
          } label: {
            stacks.frame(minHeight: 44).contentShape(Rectangle())
          }
          .disabled(store.peekSeat != nil || store.busy)
          .accessibilityLabel(player.name + " 选筹码")
        } else {
          stacks
        }
      }
      if canPeek {
        PrivateCards(store: store, seat: index, name: player.name, width: card)
      } else if let shown {
        HStack(spacing: 3) {
          ForEach(shown, id: \.self) { value in
            PlayingCard(value: value, width: card)
          }
        }
      }
    }
  }

  private var plaque: some View {
    let width = min(spot.width, (active ? 330 : dealer ? 266 : 228) * scale)
    let amount = width < 140 ? String(balance) : fmt(balance)
    let row = active && width >= 190 && player.name.count + amount.count <= 13
    let height = max(42, (row ? 58 : 72) * scale)
    let size = min(height * (row ? 0.40 : 0.31), width * 0.14)
    let layout =
      row ? AnyLayout(HStackLayout(spacing: 11 * scale)) : AnyLayout(VStackLayout(spacing: -2))
    return HStack(spacing: 6 * scale) {
      layout {
        Text(verbatim: player.paused ? player.name + " · 暂离" : player.name)
          .font(TableTheme.font(size))
        Text(verbatim: amount)
          .font(.custom("Georgia-Bold", fixedSize: size * 1.10))
          .monospacedDigit()
          .minimumScaleFactor(0.40)
      }
      .lineLimit(1)
      .minimumScaleFactor(0.48)
      .shadow(color: .black, radius: 1, y: 2)
      if dealer {
        Text("D")
          .foregroundStyle(TableTheme.bronze)
          .font(.custom("Georgia-Bold", fixedSize: size * 0.91))
          .frame(width: size * 1.62, height: size * 1.62)
          .background(
            LinearGradient(
              colors: [.white, TableTheme.gold],
              startPoint: .topLeading, endPoint: .bottomTrailing), in: Circle()
          )
          .overlay { Circle().inset(by: 2).stroke(TableTheme.brass) }
          .shadow(color: .black, radius: 2, y: 2)
          .accessibilityLabel("庄家")
      }
    }
    .padding(.horizontal, width * 0.11)
    .frame(width: width, height: height)
    .background {
      TableArt("plaque")
        .shadow(color: active ? .orange : .black, radius: active ? 8 : 3, y: active ? 0 : 3)
        .shadow(color: active ? TableTheme.gold : .clear, radius: 3)
    }
    .contentShape(Rectangle())
    .opacity(faded ? 0.62 : 1)
    .accessibilityElement(children: .combine)
    .accessibilityHint(active ? "轮到" + player.name + "行动" : "")
  }

  private func status(_ game: GameView) -> String {
    let seat = game.players[index]
    if !seat.live { return "弃牌" }
    if game.phase == .complete {
      return game.awards[index] > 0 ? "收池 " + fmt(game.awards[index]) : ""
    }
    if seat.stack == 0 { return "全下" }
    if seat.acted == 0 && seat.round == 0 { return "过牌" }
    if index == game.sb { return "小盲" }
    if index == game.bb { return "大盲" }
    return ""
  }

  @ViewBuilder
  private func contribution(_ game: GameView) -> some View {
    let amount = game.players[index].round
    let label = status(game)
    HStack(spacing: 6 * scale) {
      if active && spot.side && spot.width >= 160 {
        Text("底池 \(fmt(game.paid))")
      }
      if amount > 0 && game.phase != .complete {
        let tight = spot.width < 145 && amount >= 100_000
        if !tight {
          TableArt("chip-\(index % 4)")
            .frame(width: 36 * scale, height: 28 * scale)
            .shadow(color: .black, radius: 2, y: 2)
        }
        Text(verbatim: tight ? String(amount) : fmt(amount))
          .minimumScaleFactor(0.48)
          .layoutPriority(1)
      }
      if !label.isEmpty { Text(verbatim: label) }
    }
    .font(TableTheme.font(max(14, 20 * scale)))
    .lineLimit(1)
    .minimumScaleFactor(0.6)
    .shadow(color: .black, radius: 1, y: 1)
  }
}

private struct PrivateCards: View {
  let store: TableStore
  let seat: Int
  let name: String
  let width: CGFloat
  @Environment(\.scenePhase) private var phase
  @GestureState private var holding = false
  @FocusState private var focused: Bool
  @State private var keyDown = false
  @State private var attempted = false

  private var area: CGRect { CGRect(x: 0, y: 0, width: width * 2.2, height: width * 1.5) }

  var body: some View {
    ZStack {
      if store.peekSeat == seat && (holding || keyDown) && phase == .active {
        HStack(spacing: 3) {
          ForEach(store.peekCards, id: \.self) { card in
            PlayingCard(value: card, width: width)
          }
        }
        .privacySensitive()
      } else {
        HStack(spacing: -width * 0.12) {
          back.rotationEffect(.degrees(-6))
          back.rotationEffect(.degrees(6))
        }
        Label("按住看", systemImage: "eye")
          .font(.system(size: max(11, width * 0.32), weight: .bold))
          .padding(.horizontal, 5).padding(.vertical, 3)
          .background(.black.opacity(0.92), in: Capsule())
          .overlay { Capsule().stroke(TableTheme.brass) }
          .offset(y: width * 0.41)
      }
    }
    .frame(width: area.width, height: area.height)
    .contentShape(Rectangle())
    .gesture(
      DragGesture(minimumDistance: 0, coordinateSpace: .local)
        .updating($holding) { _, held, _ in held = true }
        .onChanged { event in
          if !attempted {
            attempted = true
            if phase == .active && area.contains(event.location) { store.peek(seat) }
          } else if !area.contains(event.location) {
            hide()
          }
        }
        .onEnded { _ in finish() }
    )
    // SwiftUI also resets gesture state for system-cancelled touches.
    .onChange(of: holding) { if !holding { finish() } }
    .focusable()
    .focused($focused)
    .onKeyPress(keys: [.space, .return], phases: [.down, .up]) { event in
      if event.phase == .down && !keyDown && !holding && phase == .active {
        keyDown = true
        store.peek(seat)
      } else if event.phase == .up {
        releaseKey()
      }
      return .handled
    }
    .onChange(of: focused) { if !focused { releaseKey() } }
    .onChange(of: phase) { if phase != .active { releaseKey() } }
    .onDisappear { finish() }
    .transaction {
      $0.animation = nil
      $0.disablesAnimations = true
    }
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(name + " 按住看牌")
    .accessibilityHint("松开或滑出即盖牌")
    .accessibilityAddTraits(.isButton)
  }

  private var back: some View {
    TableArt("back")
      .frame(width: width, height: width * 1.4)
      .clipShape(RoundedRectangle(cornerRadius: 4))
      .overlay { RoundedRectangle(cornerRadius: 4).stroke(TableTheme.ivory, lineWidth: 1.4) }
      .shadow(color: .black, radius: 2, y: 2)
  }

  private func hide() {
    if store.peekSeat == seat { store.cover() }
  }

  private func finish() {
    attempted = false
    releaseKey()
  }

  private func releaseKey() {
    keyDown = false
    hide()
  }
}

private struct BettingButtons: View {
  let store: TableStore
  let turn: Choices
  let stack: Int
  let high: Int
  let spot: Spot
  let height: CGFloat
  let panelAngle: Double

  private var allIn: Bool { turn.call > 0 && turn.call == stack }

  var body: some View {
    Group {
      if spot.width < 176 {
        VStack(spacing: 3) {
          call
          HStack(spacing: 3) {
            fold
            raise
          }
        }
      } else {
        HStack(spacing: 5) {
          fold
          call.frame(width: spot.width * 0.395)
          raise
        }
      }
    }
    .frame(width: spot.width)
  }

  private var fold: some View {
    Button("弃牌") { store.open(.fold, angle: panelAngle) }
      .buttonStyle(EnamelButtonStyle(.red, height: height))
      .disabled(turn.call == 0)
  }

  private var raise: some View {
    let onlyAllIn = turn.block == nil && turn.max <= turn.min
    return Button(onlyAllIn ? "全下" : high > 0 ? "加注" : "下注") {
      store.open(.bet, angle: panelAngle)
    }
    .buttonStyle(EnamelButtonStyle(.amber, height: height))
    .accessibilityHint(turn.block ?? "最低至 \(fmt(min(turn.min, turn.max)))")
    .disabled(turn.block != nil)
  }

  private var call: some View {
    PushButton(
      amount: turn.call, allIn: allIn, height: height, angle: spot.angle,
      flipped: panelAngle != spot.angle
    ) {
      guard !store.busy, store.panel == nil, store.peekSeat == nil,
        store.game?.turn?.seat == turn.seat
      else { return }
      if allIn {
        store.open(.allInCall, angle: panelAngle)
      } else {
        store.perform(.call(turn.seat))
      }
    }
    .zIndex(1)
  }
}

private struct PushButton: View {
  let amount: Int
  let allIn: Bool
  let height: CGFloat
  let angle: Double
  let flipped: Bool
  let submit: () -> Void
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @GestureState private var drag = CGSize.zero

  // Project screen coordinates onto the player's rail, independent of
  // whether that player chose to flip the text on the controls.
  private func progress(_ delta: CGSize) -> CGFloat {
    switch angle {
    case 90: delta.width
    case 180: delta.height
    case 270: -delta.width
    default: -delta.height
    }
  }

  private func ready(_ delta: CGSize) -> Bool {
    let sideways = angle == 90 || angle == 270 ? delta.height : delta.width
    return progress(delta) >= 36 && abs(sideways) < 85
  }

  var body: some View {
    Button(action: submit) {
      if amount == 0 {
        Text("过牌")
      } else if amount >= 100_000 || (allIn && amount >= 1_000) {
        VStack(spacing: 0) {
          Text(allIn ? "全下跟" : "跟")
          Text(verbatim: fmt(amount))
            .font(.system(size: max(11, height * 0.29), weight: .bold, design: .rounded))
            .minimumScaleFactor(0.52)
        }
      } else {
        Text(verbatim: (allIn ? "全下跟 " : "跟 ") + fmt(amount))
      }
    }
    .buttonStyle(EnamelButtonStyle(.green, height: height))
    .shadow(color: ready(drag) ? TableTheme.gold : .clear, radius: 8)
    .offset(y: reduceMotion ? 0 : min(max(0, progress(drag)), 70) * (flipped ? 1 : -1))
    .overlay {
      Color.clear
        .contentShape(Rectangle())
        .gesture(
          DragGesture(minimumDistance: 7, coordinateSpace: .global)
            .updating($drag) { event, value, _ in value = event.translation }
            .exclusively(before: TapGesture())
            .onEnded { event in
              switch event {
              case .first(let movement):
                if ready(movement.translation) { submit() }
              case .second: submit()
              }
            })
    }
    .accessibilityLabel(amount == 0 ? "过牌" : (allIn ? "全下跟 " : "跟 ") + fmt(amount))
    .accessibilityHint("轻点或推向桌心")
  }
}

extension GameView {
  fileprivate var paid: Int { players.reduce(0) { $0 + $1.paid } }

  fileprivate var potLabel: String {
    let refunds = pots?.refunds.reduce(0, +) ?? 0
    return phase == .complete ? "已派彩 " + fmt(paid - refunds) : "底池 " + fmt(paid)
  }
}

private struct CenterPot: View {
  let store: TableStore
  let game: GameView
  let layout: TableLayout

  private var scale: CGFloat { layout.scale }
  private var span: CGFloat {
    min(layout.size.width * (layout.shortLandscape ? 0.37 : 0.9), scale * 440)
  }
  private var pile: CGFloat { min(span * 0.32, scale * (game.board.isEmpty ? 145 : 108)) }

  var body: some View {
    let config = store.config
    VStack(spacing: (layout.compact ? 6 : 12) * scale) {
      Text(
        "第 \(store.number) 手　\(streets[game.street])  ·  盲注 \(fmt(config.small)) / \(fmt(config.big))"
      )
      .font(TableTheme.font(max(14, 21 * scale)))
      .lineLimit(1).minimumScaleFactor(0.6)
      .shadow(color: .black, radius: 1, y: 2)
      HStack(spacing: 8 * scale) {
        potText.rotationEffect(.degrees(180)).accessibilityHidden(true)
        TableArt("pot")
          .frame(width: pile, height: pile * 0.70)
          .shadow(color: .black, radius: 3, y: 4)
        potText
      }
      if !game.board.isEmpty {
        HStack(spacing: 7 * scale) {
          ForEach(game.board, id: \.self) { value in
            PlayingCard(value: value, width: min(51 * scale, span * 0.17))
          }
        }
      }
      controls
    }
    .frame(width: span)
    .offset(layout.centerShift(for: game.turn))
  }

  private var potText: some View {
    Text(verbatim: game.potLabel)
      .font(TableTheme.font(max(16, 26 * scale)))
      .lineLimit(1)
      .minimumScaleFactor(0.52)
      .frame(maxWidth: .infinity)
      .shadow(color: .black, radius: 1, y: 2)
  }

  @ViewBuilder
  private var controls: some View {
    let amber = EnamelButtonStyle(.amber, height: layout.actionHeight)
    let width = min(span * 0.44, max(108, 160 * scale))
    switch game.phase {
    case .betting:
      EmptyView()
    case .deal:
      HStack(spacing: 12 * scale) {
        Text(game.runout ? "请补齐公共牌" : "请发\(streets[game.street + 1]) \(game.street == 0 ? 3 : 1) 张")
          .font(TableTheme.font(max(14, 20 * scale)))
          .lineLimit(1).minimumScaleFactor(0.7)
        Button("已发牌") { store.perform(.deal) }
          .buttonStyle(amber)
          .frame(width: width)
      }
    case .reveal:
      Button("摊牌比牌") { store.open(.show) }
        .buttonStyle(amber)
        .frame(width: width)
    case .settle:
      Button(game.winners.isEmpty ? "选择赢家" : "确认派彩") { store.open(.settle) }
        .buttonStyle(amber)
        .frame(width: width)
    case .complete:
      HStack(spacing: 10 * scale) {
        Button("结算明细") { store.open(.settle) }
          .buttonStyle(EnamelButtonStyle(.leather, height: layout.actionHeight))
        Button("下一手") { store.nextHand() }
          .buttonStyle(amber)
      }
      .frame(width: width * 2)
    }
  }
}

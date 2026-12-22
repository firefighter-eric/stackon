import SwiftUI

/// One editor for the whole table. Starting the hand commits every visible
/// amount together, including the field that still has keyboard focus.
struct OpeningTable: View {
  let store: TableStore
  @State private var draft: OpeningDraft
  @State private var customAmount = 1000
  @State private var editingAll = false
  @FocusState private var focus: Field?
  @Environment(\.scenePhase) private var phase
  private enum Field: Hashable {
    case name(Int)
    case chips(Int)
    case small, big
  }

  init(store: TableStore) {
    self.store = store
    _draft = State(initialValue: OpeningDraft(store.config))
  }

  private var settings: Settings { draft.settings }
  private var players: [Player] { settings.players }
  private var total: Int { players.reduce(0) { $0 + $1.balance } }

  var body: some View {
    GeometryReader { proxy in
      let wide = proxy.size.width >= 860 && proxy.size.width >= proxy.size.height
      let narrow = proxy.size.width < 550
      let inset: CGFloat = narrow ? 14 : min(74, proxy.size.width * 0.065)
      let split = wide ? AnyLayout(HStackLayout(spacing: 32)) : AnyLayout(VStackLayout(spacing: 20))
      let small =
        proxy.size.height < 745 || (players.count >= 5 && proxy.size.height < (wide ? 855 : 1250))
      let gap: CGFloat = small || narrow ? 12 : 22
      ScrollView {
        VStack(spacing: gap) {
          header(compact: small || narrow)
          split {
            options
              .frame(maxWidth: wide ? 392 : 530)
            roster(narrow: narrow)
              .frame(maxWidth: wide ? 576 : 530)
          }
          startButton(compact: small || narrow)
        }
        .padding(.horizontal, inset)
        .padding(.vertical, small ? 20 : 36)
        .frame(maxWidth: .infinity, minHeight: proxy.size.height)
      }
      .scrollBounceBehavior(.basedOnSize)
      .scrollDismissesKeyboard(.interactively)
    }
    .background { TableArt("table").ignoresSafeArea() }
    .onChange(of: draft.settings) { if focus == nil { saveDraft() } }
    .onChange(of: focus) { if focus == nil { saveDraft() } }
    .onChange(of: phase) { if phase != .active { saveDraft() } }
    .onSubmit { advance() }
    #if os(iOS)
      .onReceive(
        NotificationCenter.default.publisher(for: UITextField.textDidBeginEditingNotification)
      ) { note in
        guard store.panel == nil, let field = note.object as? UITextField else { return }
        // The first keystroke should replace the preset, even on the iPad number pad.
        DispatchQueue.main.async { if field.isFirstResponder { field.selectAll(nil) } }
      }
      .toolbar {
        ToolbarItemGroup(placement: .keyboard) {
          if focus != nil && !editingAll {
            Button("下一项") { advance() }
            Spacer()
            Button("完成") { focus = nil }
          }
        }
      }
    #endif
  }

  private func saveDraft() {
    guard draft.problem == nil, settings != store.config else { return }
    store.configure(settings)
  }

  private func advance() {
    switch focus {
    case .name(let id): focus = .chips(id)
    case .chips(let id):
      let next = players.drop(while: { $0.id != id }).dropFirst().first
      focus = next.map { .chips($0.id) }
    case .small: focus = .big
    case .big, nil: focus = nil
    }
  }

  private func header(compact: Bool) -> some View {
    let width: CGFloat = compact ? 190 : 275
    return ZStack {
      TableArt("logo")
        .frame(width: width, height: width * 440 / 1120)
        .shadow(color: .black, radius: 3, y: 3)
        .accessibilityLabel("Stackon")
      HStack {
        Button {
          draft.settings.sound.toggle()
          store.previewSound(settings.sound)
        } label: {
          BrassIcon(
            symbol: settings.sound ? "speaker.wave.2.fill" : "speaker.slash.fill", diameter: 46)
        }
        .accessibilityLabel(settings.sound ? "关闭音效" : "打开音效")
        .accessibilityHint("开启时试听筹码声")
        Spacer()
        Button {
          focus = nil
          saveDraft()
          store.open(.help)
        } label: {
          BrassIcon(symbol: "questionmark", diameter: 46)
        }
        .accessibilityLabel("怎么玩")
      }
    }
    .frame(maxWidth: 1000)
  }

  private var options: some View {
    VStack(spacing: 15) {
      VStack(alignment: .leading, spacing: 7) {
        HStack {
          heading("参与人数")
          Spacer()
          if (3...4).contains(players.count) {
            Button {
              draft.settings.around.toggle()
            } label: {
              Label(settings.around ? "围坐" : "对坐", systemImage: "arrow.left.arrow.right")
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(TableTheme.gold)
            }
            .accessibilityHint("切换横屏座位布局")
          }
        }
        segments((2...6).map { "\($0) 人" }, selected: players.count - 2) { index in
          draft.resize(index + 2)
        }
      }
      VStack(alignment: .leading, spacing: 7) {
        HStack {
          heading("统一起始筹码")
          Spacer()
          if draft.canRestore {
            Button {
              focus = nil
              draft.restoreIndividual()
            } label: {
              Label("恢复个人筹码", systemImage: "arrow.uturn.backward")
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(TableTheme.gold)
                .lineLimit(1).minimumScaleFactor(0.7)
                .padding(.vertical, 10)
                .contentShape(Rectangle())
                .padding(.vertical, -10)
            }
          }
        }
        let values = [500, 1000, 2000]
        let common =
          players.allSatisfy { $0.balance == players[0].balance } ? players[0].balance : nil
        let choice = common.flatMap { values.firstIndex(of: $0) ?? 3 }
        segments(values.map(fmt) + ["自定"], selected: choice) { index in
          if values.indices.contains(index) {
            draft.setAll(values[index])
            store.selectChip(enabled: settings.sound)
          } else {
            customAmount = common ?? settings.start
            editingAll = true
          }
        }
        .popover(isPresented: $editingAll) {
          bulkEditor
            .presentationCompactAdaptation(.popover)
        }
      }
      HStack(spacing: 12) {
        heading("小盲")
        AmountField(title: "小盲", value: $draft.settings.small).focused($focus, equals: .small)
        heading("大盲")
        AmountField(title: "大盲", value: $draft.settings.big).focused($focus, equals: .big)
      }
      VStack(alignment: .leading, spacing: 7) {
        heading("发牌方式")
        segments(["实体牌", "电子牌"], selected: settings.digital ? 1 : 0) {
          draft.settings.digital = $0 == 1
        }
      }
    }
  }

  private var bulkEditor: some View {
    VStack(spacing: 15) {
      heading("每人起始筹码")
      AmountField(title: "统一筹码", value: $customAmount, large: true)
      HStack {
        Button("取消") { editingAll = false }
          .buttonStyle(EnamelButtonStyle(.leather))
        Button("应用到全桌") {
          draft.setAll(customAmount)
          store.selectChip(enabled: settings.sound)
          editingAll = false
        }
        .buttonStyle(EnamelButtonStyle(.amber))
        .disabled(customAmount < 1)
      }
    }
    .padding(18)
    .frame(width: 278)
    .background { TableArt("hide", tiled: true).overlay(.black.opacity(0.5)) }
  }

  private func heading(_ title: String) -> some View {
    Text(title).font(TableTheme.font(19))
      .shadow(color: .black, radius: 1, y: 1)
      .fixedSize(horizontal: true, vertical: false)
      .accessibilityAddTraits(.isHeader)
  }

  private func segments(_ choices: [String], selected: Int?, select: @escaping (Int) -> Void)
    -> some View
  {
    HStack(spacing: 0) {
      ForEach(choices.indices, id: \.self) { i in
        let on = selected == i
        Button {
          focus = nil
          select(i)
        } label: {
          Text(verbatim: choices[i])
            .font(TableTheme.font(20))
            .lineLimit(1).minimumScaleFactor(0.7)
            .foregroundStyle(on ? TableTheme.bronze : TableTheme.ivory)
            .shadow(color: on ? TableTheme.ivory : .black, radius: 1, y: 1)
            .frame(maxWidth: .infinity, minHeight: 44)
            .background { if on { TableTheme.selected } }
            .overlay(alignment: .leading) {
              if i > 0 { Rectangle().fill(TableTheme.brass).frame(width: 1) }
            }
            .contentShape(Rectangle())
        }
        .accessibilityAddTraits(on ? .isSelected : [])
      }
    }
    .clipShape(Capsule())
    .padding(5)
    .background { TableArt("bezel").shadow(color: .black, radius: 3, y: 3) }
  }

  private func roster(narrow: Bool) -> some View {
    let shape = RoundedRectangle(cornerRadius: 24, style: .continuous)
    let preview = draft.problem == nil ? settings.preview() : nil
    let gap: CGFloat = narrow ? 4 : 10
    let roleWidth: CGFloat = narrow ? 70 : 96
    return VStack(spacing: players.count > 4 ? 9 : 14) {
      HStack {
        heading("玩家与筹码")
        Spacer()
        Text("合计 " + fmt(total))
          .font(.system(size: 17, weight: .semibold, design: .rounded))
          .foregroundStyle(TableTheme.gold)
          .lineLimit(1).minimumScaleFactor(0.72)
      }
      Inlay()
      HStack(spacing: gap) {
        Text("名字").frame(maxWidth: .infinity)
        Text("个人筹码").frame(maxWidth: .infinity)
        Text("点选庄家").frame(width: roleWidth)
        Color.clear.frame(width: 44, height: 1)
      }
      .font(.system(size: 14, weight: .medium))
      .foregroundStyle(TableTheme.ivory.opacity(0.85))
      .lineLimit(1).minimumScaleFactor(0.72)
      ForEach(Array(players.enumerated()), id: \.element.id) { index, player in
        HStack(spacing: gap) {
          TextField("玩家 \(index + 1)", text: name(player))
            .multilineTextAlignment(.center)
            .inlaid()
            .focused($focus, equals: .name(player.id))
            .contentShape(Rectangle())
            .onTapGesture { focus = .name(player.id) }
            .accessibilityLabel("\(index + 1) 号位名字")
            .autocorrectionDisabled()
          HStack(spacing: 5) {
            if !narrow {
              TableArt("chip-\(index % 4)").frame(width: 27, height: 24)
                .shadow(color: .black, radius: 2, y: 2)
            }
            AmountField(title: "\(player.name) 个人筹码", value: chips(player))
              .focused($focus, equals: .chips(player.id))
              .accessibilityIdentifier("stack-\(index + 1)")
          }
          .frame(maxWidth: .infinity)
          .contentShape(Rectangle())
          .onTapGesture { focus = .chips(player.id) }
          let dealer = index == settings.button
          let role =
            dealer
            ? (players.count == 2 ? "庄家兼小盲" : "庄家")
            : preview?.sb == index ? "小盲" : preview?.bb == index ? "大盲" : "设庄"
          Button {
            focus = nil
            draft.settings.button = index
          } label: {
            Text(role)
              .font(TableTheme.font(narrow ? 14 : 16))
              .lineLimit(1).minimumScaleFactor(0.75)
              .foregroundStyle(dealer ? TableTheme.bronze : TableTheme.gold)
              .padding(.horizontal, 5)
              .frame(width: roleWidth, height: 36)
              .background { if dealer { Capsule().fill(TableTheme.selected) } }
              .overlay { Capsule().strokeBorder(TableTheme.brass, lineWidth: 1) }
              .frame(height: 44)
              .contentShape(Rectangle())
          }
          .accessibilityLabel(dealer ? player.name + " " + role : "设" + player.name + "为庄家")
          .accessibilityValue(!dealer && role != "设庄" ? role : "")
          .accessibilityAddTraits(dealer ? .isSelected : [])
          seatMenu(player)
        }
      }
      Inlay()
      if let preview {
        openingHint(preview)
      } else {
        Text(draft.problem ?? "请检查牌桌设置").foregroundStyle(.orange)
          .font(.subheadline).fixedSize(horizontal: false, vertical: true)
      }
    }
    .padding(.horizontal, narrow ? 14 : 24)
    .padding(.vertical, 22)
    .background {
      TableArt("hide", tiled: true)
        .overlay(.black.opacity(0.49))
        .clipShape(shape)
        .overlay { shape.strokeBorder(.black.opacity(0.6), lineWidth: 9) }
        .overlay { shape.strokeBorder(TableTheme.rim, lineWidth: 3) }
        .overlay {
          shape.inset(by: 7).strokeBorder(
            TableTheme.brass.opacity(0.55), style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
        }
        .shadow(color: .black.opacity(0.72), radius: 10, y: 6)
    }
  }

  private func openingHint(_ game: GameView) -> some View {
    VStack(spacing: 5) {
      if let turn = game.turn {
        Text("翻牌前 · " + players[turn.seat].name + " 先行动")
          .font(.system(size: 16, weight: .semibold))
          .foregroundStyle(TableTheme.gold)
        if players.count == 2 {
          Text("庄家兼小盲，翻牌后大盲先行动。每手换庄。")
        } else {
          Text("庄家左手依次是小盲、大盲。每手顺时针换庄。")
        }
      } else {
        Text("交盲注后已有玩家全下，本手无需再下注。")
      }
    }
    .font(.system(size: 14))
    .multilineTextAlignment(.center)
    .fixedSize(horizontal: false, vertical: true)
  }

  private func seatMenu(_ p: Player) -> some View {
    Menu {
      Button("前移一位") { move(p.id, by: -1) }
      if players.count > 2 { Button("后移一位") { move(p.id, by: 1) } }
      Button(p.flipped ? "恢复朝向" : "转向 180°") {
        if let i = players.firstIndex(where: { $0.id == p.id }) {
          draft.settings.players[i].flipped.toggle()
        }
      }
      if players.count > 2 {
        Button("移除座位", role: .destructive) {
          focus = nil
          draft.remove(p.id)
        }
      }
    } label: {
      Image(systemName: p.flipped ? "arrow.uturn.down.circle.fill" : "ellipsis.circle")
        .font(.system(size: 24)).foregroundStyle(TableTheme.gold)
        .frame(width: 44, height: 44).contentShape(Rectangle())
    }
    .menuStyle(.borderlessButton)
    .menuIndicator(.hidden)
    .frame(width: 44)
    .accessibilityLabel(p.name + " 换位与转向")
  }

  private func move(_ id: Int, by delta: Int) {
    focus = nil
    if let i = players.firstIndex(where: { $0.id == id }) {
      draft.settings.move(i, by: delta)
    }
  }

  private func name(_ p: Player) -> Binding<String> {
    Binding(
      get: { players.first { $0.id == p.id }?.name ?? p.name },
      set: { value in
        if let i = players.firstIndex(where: { $0.id == p.id }) {
          draft.settings.players[i].name = String(value.prefix(10))
        }
      })
  }

  private func chips(_ p: Player) -> Binding<Int> {
    Binding(
      get: { players.first { $0.id == p.id }?.balance ?? p.balance },
      set: { draft.setChips($0, for: p.id) })
  }

  private func startButton(compact: Bool) -> some View {
    Button {
      focus = nil
      store.start(settings)
    } label: {
      Text("开始游戏")
        .tracking(1.6)
        .font(TableTheme.font(compact ? 25 : 31))
        .foregroundStyle(TableTheme.bronze)
        .shadow(color: TableTheme.ivory, radius: 1, y: 1)
        .frame(maxWidth: compact ? 262 : 325)
        .frame(height: compact ? 61 : 75)
        .background { TableArt("gold").shadow(color: .black, radius: 4, y: 5) }
        .contentShape(Capsule())
    }
    .disabled(draft.problem != nil)
    .opacity(draft.problem == nil ? 1 : 0.55)
    .accessibilityIdentifier("start")
  }
}

#Preview("双人开局") {
  OpeningTable(store: TableStore(file: URL.temporaryDirectory.appending(path: UUID().uuidString)))
    .background(.black).foregroundStyle(TableTheme.ivory).buttonStyle(.plain)
}

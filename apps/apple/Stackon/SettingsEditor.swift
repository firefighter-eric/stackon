import SwiftUI

struct AmountField: View {
  let title: String
  @Binding var value: Int
  var digits = 8
  var large = false

  var body: some View {
    TextField(
      "0",
      text: Binding(
        get: { value == 0 ? "" : String(value) },
        set: { text in
          guard text.count <= digits, text.allSatisfy({ $0.isASCII && $0.isNumber }) else { return }
          value = Int(text) ?? 0
        })
    )
    #if os(iOS)
      .keyboardType(.numberPad)
    #endif
    .accessibilityLabel(title)
    .multilineTextAlignment(.center)
    .font(.system(size: large ? 25 : 18, weight: .semibold, design: .monospaced))
    .minimumScaleFactor(0.6)
    .inlaid()
  }
}

extension View {
  func inlaid() -> some View {
    self.textFieldStyle(.plain)
      .padding(.horizontal, 7)
      .frame(maxWidth: .infinity, minHeight: 44)
      .foregroundStyle(TableTheme.ivory)
      .background(.black.opacity(0.48), in: RoundedRectangle(cornerRadius: 11))
      .overlay {
        RoundedRectangle(cornerRadius: 11).strokeBorder(
          TableTheme.brass.opacity(0.85), lineWidth: 1)
      }
  }
}

/// Keep edits off the live table until the entire configuration is valid.
struct SettingsEditor: View {
  let store: TableStore
  @State private var draft: Settings
  @State private var departed: [Player]
  @State private var added: [Int: Int] = [:]
  @State private var selected: Int

  init(store: TableStore) {
    self.store = store
    let original = store.settled
    _draft = State(initialValue: original)
    _departed = State(initialValue: store.left)
    _selected = State(initialValue: original.players[0].id)
  }
  private var index: Int { draft.players.firstIndex(where: { $0.id == selected }) ?? 0 }
  private var current: Player { draft.players[index] }
  private var result: Settings {
    var c = draft
    for i in c.players.indices {
      let amount = added[c.players[i].id] ?? 0
      c.players[i].balance += amount
      c.players[i].buy += amount
    }
    return c
  }
  private func name(_ p: Player) -> Binding<String> {
    Binding(
      get: { draft.players.first(where: { $0.id == p.id })?.name ?? p.name },
      set: { text in
        guard let i = draft.players.firstIndex(where: { $0.id == p.id }) else { return }
        draft.players[i].name = String(text.prefix(10))
      })
  }
  var body: some View {
    VStack(spacing: 12) {
      HStack(spacing: 9) {
        labeled("小盲", $draft.small)
        labeled("大盲", $draft.big)
        labeled("新玩家筹码", $draft.start)
      }
      HStack {
        Button(draft.around ? "三四人围坐" : "三四人对坐") { draft.around.toggle() }
        Button(draft.sound ? "音效　开" : "音效　关") {
          draft.sound.toggle()
          store.previewSound(draft.sound)
        }
      }
      Inlay()
      seatPicker
      let p = current
      HStack(alignment: .bottom, spacing: 12) {
        VStack(spacing: 6) {
          Text("玩家名").font(.subheadline)
          TextField("名字", text: name(p)).multilineTextAlignment(.center).inlaid()
            .accessibilityLabel("玩家名")
        }
        labeled("补码", Binding(get: { added[p.id] ?? 0 }, set: { added[p.id] = $0 }))
      }.id(p.id)
      Text("余额 \(fmt(p.balance))　补码后 \(fmt(p.balance+(added[p.id] ?? 0)))")
        .monospacedDigit().lineLimit(1).minimumScaleFactor(0.65)
      if p.balance == 0 && (added[p.id] ?? 0) == 0 {
        Text("没有筹码时自动跳过本座。").font(.footnote).foregroundStyle(TableTheme.gold)
      }
      HStack {
        Button("前移") { move(-1) }
        Button("后移") { move(1) }
        Button("转向 180°") { draft.players[index].flipped.toggle() }
      }
      HStack {
        Button(p.paused ? "恢复入座" : "暂停入座") { draft.players[index].paused.toggle() }
          .buttonStyle(EnamelButtonStyle(p.paused ? .amber : .leather))
        Button("加座") {
          draft.add(avoiding: departed)
          selected = draft.players.last?.id ?? selected
        }
        .disabled(draft.players.count >= 6)
        Button("离桌") { remove() }
          .disabled(draft.players.count <= 2)
      }
      if let problem = result.problem { Text(problem).font(.subheadline).foregroundStyle(.orange) }
      Button("保存并开下一手") {
        store.begin(result, left: departed)
      }
      .buttonStyle(EnamelButtonStyle(.amber, height: 49))
      .disabled(result.problem != nil)
    }
  }
  private var seatPicker: some View {
    let players = draft.players
    return LazyVGrid(
      columns: Array(
        repeating: GridItem(.flexible(), spacing: 6),
        count: players.count == 4 ? 2 : min(3, players.count)),
      spacing: 8
    ) {
      ForEach(players) { p in
        let title = p.name.isEmpty ? "未命名" : p.name
        Button(title + (p.paused ? " · 停" : "")) { selected = p.id }
          .buttonStyle(EnamelButtonStyle(p.id == selected ? .amber : .leather))
          .accessibilityAddTraits(p.id == selected ? .isSelected : [])
      }
    }
  }
  private func labeled(_ label: String, _ value: Binding<Int>) -> some View {
    VStack(spacing: 6) {
      Text(label).font(.subheadline).lineLimit(1).minimumScaleFactor(0.75)
      AmountField(title: label, value: value)
    }
  }
  private func move(_ offset: Int) {
    draft.move(index, by: offset)
  }
  private func remove() {
    guard draft.players.count > 2 else { return }
    let i = index
    let button = draft.players[draft.button].id
    let removed = draft.players.remove(at: i)
    added.removeValue(forKey: removed.id)
    if store.config.players.contains(where: { $0.id == removed.id }) {
      departed.append(removed)
    }
    draft.button = draft.players.firstIndex(where: { $0.id == button }) ?? 0
    selected = draft.players[min(i, draft.players.count - 1)].id
  }
}

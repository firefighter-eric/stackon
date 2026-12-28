import Foundation
import Observation

struct Player: Codable, Identifiable, Equatable {
  let id: Int
  var name: String
  var balance, buy: Int
  var paused = false
  var flipped = false
  init(id: Int, start: Int = 1000) {
    self.id = id
    name = "玩家 \(id+1)"
    balance = start
    buy = start
  }
  var seated: Bool { !paused && balance > 0 }
}
struct Settings: Codable, Equatable {
  var players = (0..<2).map { Player(id: $0) }
  var digital = false, around = true, sound = true
  var button = 0, small = 5, big = 10, start = 1000
  var problem: String? {
    if !(2...6).contains(players.count) || players.filter({ $0.seated }).count < 2 {
      return "请至少安排两位有筹码的玩家"
    }
    if !(1...99_999_999).contains(start) || small < 1 || big <= small || big > 99_999_999 {
      return "请检查起始筹码与大小盲"
    }
    let names = players.map { $0.name.trimmingCharacters(in: .whitespacesAndNewlines) }
    if names.contains(where: { $0.isEmpty || $0.count > 10 }) || Set(names).count != names.count {
      return "名字请填 1–10 个字，不能重复"
    }
    if players.contains(where: { !(0...100_000_000_000).contains($0.balance) }) {
      return "个人筹码超出范围"
    }
    return nil
  }
  mutating func add(avoiding left: [Player] = []) {
    guard players.count < 6 else { return }
    let id = ((players + left).map { $0.id }.max() ?? -1) + 1
    var player = Player(id: id, start: start)
    while players.contains(where: { $0.name == player.name }) { player.name += "号" }
    players.append(player)
  }

  mutating func move(_ index: Int, by delta: Int) {
    let other = (index + delta + players.count) % players.count
    let dealer = players[button].id
    players.swapAt(index, other)
    button = players.firstIndex { $0.id == dealer } ?? 0
  }

  // Ask the same engine used at deal time. A short blind may already be all in.
  func preview() -> GameView? {
    guard problem == nil else { return nil }
    return try? Hand(
      stacks: players.map { $0.seated ? $0.balance : 0 }, button: button,
      small: small, big: big, deck: nil
    ).replay()
  }
}

/// Keep seats that disappear while trying different table sizes, without
/// including them in the saved table, its total or the hand sent to Rust.
struct OpeningDraft {
  var settings: Settings
  private var reserve: [Player] = []
  private var individual: (start: Int, stacks: [Int: Int])?
  var canRestore: Bool { individual != nil }

  init(_ settings: Settings) { self.settings = settings }

  var problem: String? {
    if let seat = settings.players.firstIndex(where: { !$0.seated }) {
      return "请填写 \(seat + 1) 号位的起始筹码"
    }
    if settings.small < 1 || settings.big <= settings.small {
      return "小盲至少为 1，大盲须高于小盲"
    }
    return settings.problem
  }

  mutating func resize(_ count: Int) {
    guard (2...6).contains(count) else { return }
    while settings.players.count > count {
      reserve.append(settings.players.removeLast())
    }
    while settings.players.count < count {
      if let player = reserve.popLast() {
        settings.players.append(player)
      } else {
        settings.add()
      }
    }
    if settings.button >= count { settings.button = 0 }
  }

  mutating func setChips(_ amount: Int, for id: Int) {
    // A focused TextField can echo the preset when focus resigns. Only
    // an actual individual edit supersedes the saved stacks.
    guard let i = settings.players.firstIndex(where: { $0.id == id }),
      settings.players[i].balance != amount
    else { return }
    individual = nil
    settings.players[i].balance = amount
    settings.players[i].buy = amount
  }

  mutating func setAll(_ amount: Int) {
    guard (1...99_999_999).contains(amount) else { return }
    let all = settings.players + reserve
    if Set(all.map(\.balance)).count > 1 {
      individual = (
        settings.start, Dictionary(uniqueKeysWithValues: all.map { ($0.id, $0.balance) })
      )
    }
    settings.start = amount
    applyStacks([:])
  }

  mutating func restoreIndividual() {
    guard let original = individual else { return }
    settings.start = original.start
    applyStacks(original.stacks)
    individual = nil
  }

  private mutating func applyStacks(_ stacks: [Int: Int]) {
    for i in settings.players.indices {
      let amount = stacks[settings.players[i].id] ?? settings.start
      settings.players[i].balance = amount
      settings.players[i].buy = amount
    }
    for i in reserve.indices {
      let amount = stacks[reserve[i].id] ?? settings.start
      reserve[i].balance = amount
      reserve[i].buy = amount
    }
  }

  mutating func remove(_ id: Int) {
    guard settings.players.count > 2, let i = settings.players.firstIndex(where: { $0.id == id })
    else { return }
    let dealer = settings.players[settings.button].id
    reserve.append(settings.players.remove(at: i))
    settings.button = settings.players.firstIndex { $0.id == dealer } ?? 0
  }
}
enum Panel: Hashable {
  case menu, help, instructions, history, archives
  case bet, undo, show, settle, between, fold, allInCall, end, reset
}

private struct Session: Codable {
  var schema = 1
  var config = Settings()
  var hand: Hand?
  var number = 0
  var closed = false
  var left: [Player] = []
  var log: [String] = []
  var undo: [Int] = []
  // Optional so a table already on the device can still be resumed.
  var archiveID: UUID?
  var endedAt: Date?
}

/// Only public information survives closing a table. Never archive a Hand or a deck.
struct TableRecord: Codable, Identifiable, Sendable {
  let id: String
  let endedAt: Date?
  let number, small, big: Int
  let digital: Bool
  let players, left: [Player]
  let log: [String]
}

struct ArchiveIndex: Sendable {
  var records: [TableRecord] = []
  var unreadable = 0

  static func read(directory: URL, closed: TableRecord?) async throws -> Self {
    try await Task.detached(priority: .userInitiated) {
      var index = Self()
      if let closed { index.records.append(closed) }
      let urls: [URL]
      do {
        urls = try FileManager.default.contentsOfDirectory(
          at: directory, includingPropertiesForKeys: nil, options: .skipsHiddenFiles)
      } catch CocoaError.fileReadNoSuchFile {
        return index
      }
      for url in urls where url.pathExtension == "json" {
        do {
          let item = try JSONDecoder().decode(TableRecord.self, from: Data(contentsOf: url))
          if item.id != closed?.id { index.records.append(item) }
        } catch { index.unreadable += 1 }
      }
      index.records.sort { ($0.endedAt ?? .distantPast) > ($1.endedAt ?? .distantPast) }
      return index
    }.value
  }
}

@MainActor @Observable final class TableStore {
  private var state = Session()
  private(set) var game: GameView?
  private(set) var peekSeat: Int?
  private(set) var peekCards: [Int] = []
  private(set) var panel: Panel?
  private(set) var angle: Double = 0
  private(set) var busy = false
  var error: String?
  private(set) var loadFailed = false
  private let file: URL
  private let audio: (any TableSoundOutput)?
  var config: Settings { state.config }
  var hand: Hand? { state.hand }
  var number: Int { state.number }
  var canUndo: Bool { !state.undo.isEmpty }
  var undoEntries: [String] { state.undo.reversed().map { state.log[$0] } }
  var history: [String] { state.log }
  var left: [Player] { state.left }
  var closed: Bool { state.closed }
  private var archiveDirectory: URL { file.appendingPathExtension("history") }
  private var closedRecord: TableRecord? {
    guard closed else { return nil }
    return TableRecord(
      id: state.archiveID?.uuidString ?? "legacy", endedAt: state.endedAt, number: number,
      small: config.small, big: config.big, digital: config.digital,
      players: config.players, left: left, log: history)
  }

  func archives() async throws -> ArchiveIndex {
    try await ArchiveIndex.read(directory: archiveDirectory, closed: closedRecord)
  }

  init(file: URL? = nil, audio: (any TableSoundOutput)? = nil) {
    self.audio = audio
    self.file = file ?? URL.applicationSupportDirectory.appending(path: "Stackon/table-v1.json")
    guard FileManager.default.fileExists(atPath: self.file.path) else { return }
    do {
      let saved = try JSONDecoder().decode(Session.self, from: Data(contentsOf: self.file))
      guard saved.schema == 1, (2...6).contains(saved.config.players.count),
        saved.config.players.indices.contains(saved.config.button),
        Set(saved.config.players.map(\.id)).count == saved.config.players.count,
        saved.undo.allSatisfy({ saved.log.indices.contains($0) }),
        saved.undo.count <= (saved.hand?.actions.count ?? 0),
        saved.hand.map({
          $0.stacks.count == saved.config.players.count && $0.button == saved.config.button
        }) ?? true
      else { throw TableError("存档不兼容") }
      let v = try saved.hand?.replay()
      state = saved
      game = v
    } catch {
      self.error = "无法恢复牌桌，已保留本机存档。" + error.localizedDescription
      loadFailed = true
    }
  }
  func cover() {
    peekCards = []
    peekSeat = nil
  }
  func peek(_ seat: Int) {
    guard !busy, peekSeat == nil, panel == nil, let hand else { return }
    do {
      peekCards = try hand.peek(seat)
      peekSeat = seat
    } catch { cover() }
  }
  func open(_ panel: Panel, angle: Double = 0) {
    guard !busy, peekSeat == nil else { return }
    self.panel = panel
    self.angle = angle
  }
  func close() {
    panel = nil
    angle = 0
    cover()
  }

  private func write(_ value: some Encodable, to url: URL) throws {
    try FileManager.default.createDirectory(
      at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
    let data = try JSONEncoder().encode(value)
    #if os(iOS)
      try data.write(to: url, options: [.atomic, .completeFileProtection])
    #else
      try data.write(to: url, options: .atomic)
    #endif
  }

  /// The candidate must replay and persist before it becomes visible.
  private func save(_ next: Session, sounds: [TableSound] = []) {
    guard !loadFailed else { return }
    do {
      let v = try next.hand?.replay()
      try write(next, to: file)
      let muted = state.config.sound && !next.config.sound
      state = next
      game = v
      close()
      if muted { audio?.stop() }
      if next.config.sound && !sounds.isEmpty { audio?.play(sounds) }
    } catch { self.error = error.localizedDescription }
  }

  func configure(_ draft: Settings) {
    guard hand == nil, !closed else { return }
    if let issue = draft.problem {
      error = issue
      return
    }
    var next = state
    next.config = draft
    save(next)
  }
  func stopSound() { audio?.stop() }
  func previewSound(_ enabled: Bool) {
    if enabled { audio?.play([.call]) } else { stopSound() }
  }
  func selectChip(enabled: Bool? = nil) {
    if enabled ?? config.sound { audio?.play([.chip]) }
  }
  func sound() {
    var next = state
    next.config.sound.toggle()
    save(next, sounds: [.call])
  }
  func start(_ draft: Settings) {
    guard hand == nil, !closed else { return }
    if let problem = OpeningDraft(draft).problem {
      error = problem
      return
    }
    begin(draft, left: [])
  }
  var settled: Settings {
    var draft = config
    if let game, game.phase == .complete {
      for i in draft.players.indices where !draft.players[i].paused {
        draft.players[i].balance = game.players[i].stack
      }
    }
    return draft
  }
  func nextHand() {
    guard game?.phase == .complete else { return }
    if settled.problem != nil {
      open(.between)
      return
    }
    begin(settled, left: left)
  }
  var nextHandPreview: Settings? {
    guard let game, game.phase == .complete else { return nil }
    var next = settled
    guard next.problem == nil else { return nil }
    next.button = nextDealer(next, previous: game)
    return next
  }
  /// Pick the next live seat, rotating the BB rather than the dealer
  /// when a previously multiway table becomes heads up.
  private func nextDealer(_ new: Settings, previous: GameView) -> Int {
    let two = new.players.filter { $0.seated }.count == 2
    let old = config.players
    let ix = two ? previous.bb : config.button
    var anchor = -1
    for offset in old.indices {
      let id = old[(ix + old.count - offset) % old.count].id
      if let found = new.players.firstIndex(where: { $0.id == id }) {
        anchor = found
        break
      }
    }
    let order = new.players.indices.map { (anchor + 1 + $0) % new.players.count }.filter {
      new.players[$0].seated
    }
    return order[two ? 1 : 0]
  }
  func begin(_ draft: Settings, left departed: [Player]) {
    guard !closed, hand == nil || game?.phase == .complete else { return }
    if let problem = draft.problem {
      error = problem
      return
    }
    var c = draft
    for i in c.players.indices {
      c.players[i].name = c.players[i].name.trimmingCharacters(in: .whitespacesAndNewlines)
    }
    if let game { c.button = nextDealer(c, previous: game) }
    guard c.players.indices.contains(c.button), c.players[c.button].seated else {
      error = "请指定一位在座的庄家"
      return
    }
    let h = Hand(
      stacks: c.players.map { $0.seated ? $0.balance : 0 }, button: c.button, small: c.small,
      big: c.big, deck: c.digital ? Array(0..<52).shuffled() : nil)
    do {
      let g = try h.replay()
      var next = state
      for p in c.players {
        if let old = config.players.first(where: { $0.id == p.id }) {
          if game != nil && p.buy > old.buy {
            next.log.append("\(p.name) 补码 \(fmt(p.buy-old.buy))")
          }
        } else {
          next.log.append("\(p.name) 入座 \(fmt(p.buy))")
        }
      }
      for p in departed.dropFirst(left.count) { next.log.append("\(p.name) 离桌 \(fmt(p.balance))") }
      next.number += 1
      next.config = c
      next.hand = h
      next.undo = []
      next.left = departed
      next.log.append(
        "第 \(next.number) 手 · 庄家 \(c.players[c.button].name) · 盲注 \(fmt(c.small))/\(fmt(c.big))")
      next.log.append(
        "\(c.players[g.sb].name) 小盲 \(fmt(g.players[g.sb].paid)) · \(c.players[g.bb].name) 大盲 \(fmt(g.players[g.bb].paid))"
      )
      // Short blinds can run out the entire board before the first action.
      if !g.board.isEmpty { next.log.append(g.boardLog) }
      save(next, sounds: [.begin])
    } catch { self.error = error.localizedDescription }
  }

  func perform(_ action: Action) {
    guard !busy, peekSeat == nil, let hand, let game else { return }
    do {
      let candidate = hand.applying(action)
      let after = try candidate.replay()
      var next = state
      next.hand = candidate
      next.undo.append(next.log.count)
      if after.board.count != game.board.count { next.undo = [] }
      let players = config.players
      let label = streets[game.street] + " · "
      let message: String
      switch action {
      case .deal:
        next.undo = []
        message = game.runout ? "补齐公共牌" : "已发" + streets[after.street]
      case .show:
        next.undo = []
        let results = players.indices.compactMap { i -> String? in
          guard let rank = after.ranks[i], after.shown[i] != nil else { return nil }
          return players[i].name + " " + ranks[rank]
        }
        message = (["摊牌"] + results).joined(separator: " · ")
      case .fold(let i): message = label + players[i].name + " 弃牌"
      case .call(let i):
        let due = game.turn?.call ?? 0
        message = label + players[i].name + (due == 0 ? " 过牌" : " 跟 " + fmt(due))
      case .raise(let i, let to):
        message = label + players[i].name + (game.high == 0 ? " 下注 " : " 加到 ") + fmt(to)
      case .pay:
        var lines: [String] = []
        for i in after.players.indices {
          if let amount = after.pots?.refunds[i], amount > 0 {
            lines.append(players[i].name + " 退回 " + fmt(amount))
          }
          if after.awards[i] > 0 { lines.append(players[i].name + " 收池 " + fmt(after.awards[i])) }
        }
        message = lines.joined(separator: " · ")
      }
      next.log.append(message)
      if after.board.count > game.board.count { next.log.append(after.boardLog) }
      save(next, sounds: TableSound.cues(for: action, before: game, after: after))
      #if os(iOS) || os(macOS)
        busy = true
        Task {
          try? await Task.sleep(for: .milliseconds(190))
          busy = false
        }
      #endif
    } catch { self.error = error.localizedDescription }
  }
  func rewind(_ count: Int) {
    guard !busy, count > 0, count <= state.undo.count, var hand else { return }
    var next = state
    hand.actions.removeLast(count)
    next.hand = hand
    next.log.append("撤销 · " + undoEntries.prefix(count).joined(separator: "、"))
    next.undo.removeLast(count)
    save(next, sounds: [.undo])
  }
  func finish() {
    guard let game else { return }
    var next = state
    if game.phase == .complete {
      next.config = settled
    } else {
      next.number -= 1
      next.log.append("本手作废，退回全部投入")
    }
    next.hand = nil
    next.undo = []
    next.closed = true
    next.archiveID = UUID()
    next.endedAt = Date()
    save(next)
  }
  func reset() {
    guard let record = closedRecord else { return }
    // The closed save is itself the latest record until we replace it. Copy it
    // first. Retrying after interruption uses the same key and cannot duplicate it.
    do {
      try write(record, to: archiveDirectory.appending(path: record.id + ".json"))
    } catch {
      self.error = "无法保存历史牌局，已保留本桌结算。" + error.localizedDescription
      return
    }
    var fresh = Session()
    fresh.config = config
    fresh.config.button = 0
    fresh.config.players = config.players.enumerated().map { i, p in
      var q = Player(id: i, start: config.start)
      q.name = p.name
      q.flipped = p.flipped
      return q
    }
    save(fresh)
  }
}

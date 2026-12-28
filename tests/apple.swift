import AVFAudio
import Foundation

// Run with tests/apple.sh. This links the production Rust archive and Swift store.
private struct Failure: Error, CustomStringConvertible {
  let description: String
}

private func check(_ ok: Bool, test: String = #function, line: Int = #line) throws {
  if !ok { throw Failure(description: "\(test) failed at apple.swift:\(line)") }
}

private func rejects<T>(_ request: @autoclosure () throws -> T, line: Int = #line) throws {
  do {
    _ = try request()
    throw Failure(description: "Expected rejection at apple.swift:\(line)")
  } catch let error as TableError {
    try check(!error.message.isEmpty, line: line)
  }
}

private func hand(_ stacks: [Int], deck: [Int]? = nil, actions: [Action] = []) -> Hand {
  Hand(stacks: stacks, button: 0, small: 5, big: 10, deck: deck, actions: actions)
}

private func betting() throws {
  let start = hand([500, 500])
  let blinds = try start.replay()
  try check(blinds.sb == 0 && blinds.bb == 1 && blinds.turn?.call == 5)
  try rejects(try start.peek(0))
  for invalid in [Action.call(1), .raise(0, to: 19), .raise(0, to: 501), .deal, .show] {
    try rejects(try start.applying(invalid).replay())
  }
  let option = start.applying(.call(0))
  let bb = try option.replay().turn
  try check(bb?.seat == 1 && bb?.call == 0 && bb?.block == nil)
  try rejects(try option.applying(.fold(1)).replay())
  let flop = option.applying(.raise(1, to: 30)).applying(.call(0)).applying(.deal)
  try check(flop.replay().turn?.seat == 1)
  let bet = try flop.applying(.raise(1, to: 20)).replay()
  try check(bet.turn?.call == 20 && bet.turn?.min == 40)
  try check(bet.players.map(\.paid) == [30, 50] && bet.players.map(\.round) == [0, 20])

  let short = hand([1000, 38, 1000], actions: [.raise(0, to: 30), .raise(1, to: 38)])
  let fresh = try short.replay().turn
  try check(fresh?.seat == 2 && fresh?.min == 58 && fresh?.block == nil)
  let called = short.applying(.call(2))
  let prior = try called.replay().turn
  try check(prior?.seat == 0 && prior?.call == 8 && prior?.block != nil)
  try rejects(try called.applying(.raise(0, to: 1000)).replay())
  let reopened = try hand(
    [38, 50, 900, 900],
    actions: [.raise(3, to: 30), .raise(0, to: 38), .raise(1, to: 50), .call(2)]
  ).replay().turn
  try check(reopened?.seat == 3 && reopened?.min == 70 && reopened?.block == nil)
}

private func payouts() throws {
  let allIn = hand([400, 100, 250], actions: [.raise(0, to: 400), .call(1), .call(2)])
  let waiting = try allIn.replay()
  try check(waiting.phase == .deal && waiting.runout)
  let settle = allIn.applying(.deal)
  let view = try settle.replay()
  try check(view.phase == .settle && view.winners.isEmpty && view.board.isEmpty)
  try check(view.pots?.refunds == [150, 0, 0])
  try check(view.pots?.pots.map(\.amount) == [300, 300])
  try check(view.pots?.pots.map(\.eligible) == [[0, 1, 2], [0, 2]])
  for invalid in [[[1]], [[1], [1]], [[1], [2, 2]], [[], [2]]] {
    try rejects(try settle.applying(.pay(invalid)).replay())
  }
  let paid = settle.applying(.pay([[1], [2]]))
  let restored = try JSONDecoder().decode(Hand.self, from: JSONEncoder().encode(paid))
  try check(restored.replay().players.map(\.stack) == [150, 300, 300])
  try rejects(try restored.applying(.pay([[1], [2]])).replay())

  let odd = try hand(
    [100, 50, 50],
    actions: [.raise(0, to: 25), .raise(1, to: 50), .call(2), .fold(0), .deal, .pay([[2, 1]])]
  ).replay()
  try check(odd.awards == [0, 63, 62])
  let layered = try hand(
    [50, 100, 200, 200],
    actions: [.raise(3, to: 200), .call(0), .call(1), .call(2), .deal, .pay([[0], [1], [2, 3]])]
  ).replay()
  try check(layered.awards == [200, 150, 100, 100])
}

private func electronicCards() throws {
  // Burn cards at indices 4, 8 and 10 leave a royal flush on the board.
  let deck = [0, 1, 2, 3, 4, 8, 9, 10, 5, 11, 6, 12, 7] + Array(13..<52)
  let start = hand([200, 200], deck: deck)
  try rejects(try hand([200, 200], deck: Array(repeating: 0, count: 52)).replay())
  try check(start.peek(0) == [0, 2] && start.peek(1) == [1, 3])
  try check(start.replay().shown == [nil, nil])
  let fold = start.applying(.fold(0))
  try rejects(try fold.peek(0))
  try check(fold.replay().shown == [nil, nil])
  let runout = start.applying(.raise(0, to: 200)).applying(.call(1))
  let hidden = try runout.replay()
  try check(hidden.phase == .reveal && hidden.board == [8, 9, 10, 11, 12])
  try check(hidden.shown == [nil, nil] && hidden.winners.isEmpty)
  let shown = runout.applying(.show)
  let result = try shown.replay()
  try check(result.shown == [[0, 2], [1, 3]] && result.ranks == [8, 8])
  try check(result.winners == [[0, 1]])
  try rejects(try shown.applying(.pay([[1]])).replay())
  try check(shown.applying(.pay(result.winners)).replay().awards == [200, 200])
}

@MainActor private final class SoundTrace: TableSoundOutput {
  var events: [[TableSound]] = []
  var stops = 0
  func play(_ cues: [TableSound]) { events.append(cues) }
  func stop() { stops += 1 }
}

@main @MainActor
struct AppleTests {
  // Wait for the app's tap guard instead of relying on a specific delay.
  static func act(_ table: TableStore, _ actions: Action..., line: Int = #line) async throws {
    for action in actions {
      let prior = table.hand?.actions.count ?? 0
      table.perform(action)
      if let error = table.error { throw Failure(description: "apple.swift:\(line) \(error)") }
      try check(table.hand?.actions.count == prior + 1, line: line)
      let deadline = ContinuousClock.now + .seconds(3)
      while table.busy {
        try check(ContinuousClock.now < deadline, line: line)
        try await Task.sleep(for: .milliseconds(10))
      }
    }
  }

  static func soundEffects(_ url: URL) async throws {
    let folder = URL(filePath: "apps/chips/public/sounds", directoryHint: .isDirectory)
    for cue in TableSound.allCases {
      let clip = try AVAudioPlayer(contentsOf: folder.appending(path: cue.rawValue + ".wav"))
      try check(clip.numberOfChannels == 1 && (0.1...0.8).contains(clip.duration))
    }
    let trace = SoundTrace()
    var table = TableStore(file: url, audio: trace)
    table.start(table.config)
    table.perform(.call(1))
    try check(table.error != nil && trace.events == [[.begin]])
    table.error = nil
    table.sound()
    table.selectChip()
    try await act(table, .call(0))
    try check(trace.events == [[.begin]] && trace.stops == 1)
    table = TableStore(file: url, audio: trace)
    try check(!table.config.sound && trace.events.count == 1)
    table.sound()
    table.selectChip()
    try await act(table, .call(1), .deal, .raise(1, to: 20))
    table.rewind(1)
    try await act(table, .raise(1, to: 20), .fold(0), .pay([[1]]))
    try check(
      trace.events == [
        [.begin], [.call], [.chip], [.check], [.flop], [.raise], [.undo], [.raise], [.fold],
        [.payout],
      ])

    let digital = TableStore(file: url.appendingPathExtension("digital"), audio: trace)
    var settings = digital.config
    settings.digital = true
    trace.events = []
    digital.start(settings)
    digital.peek(0)
    digital.cover()
    try check(trace.events == [[.begin]])
    try await act(
      digital, .call(0), .call(1), .call(1), .call(0), .raise(1, to: 990), .call(0), .show)
    try check(
      trace.events == [
        [.begin], [.call], [.check, .flop], [.check], [.check, .deal], [.allin], [.allin, .deal],
        [.reveal],
      ])
    trace.events = []
    let blocked = TableStore(file: url.appending(path: "not-a-file"), audio: trace)
    blocked.start(settings)
    try check(blocked.error != nil && trace.events.isEmpty)
  }

  static func opening(_ url: URL) async throws {
    var table = TableStore(file: url)
    var draft = OpeningDraft(table.config)
    try check(draft.settings.players.count == 2 && !draft.settings.digital)
    for size in 2...6 {
      draft.resize(size)
      for dealer in 0..<size {
        draft.settings.button = dealer
        let preview = draft.settings.preview()
        try check(preview?.sb == (size == 2 ? dealer : (dealer + 1) % size))
        try check(preview?.bb == (size == 2 ? 1 - dealer : (dealer + 2) % size))
        try check(preview?.turn?.seat == (size == 2 ? dealer : (dealer + 3) % size))
      }
    }
    draft.settings.players[5].name = "阿六"
    draft.setChips(3805, for: 5)
    draft.resize(2)
    try check(draft.settings.button == 0 && draft.settings.players.count == 2)
    draft.resize(6)
    try check(draft.settings.players.last?.name == "阿六")
    try check(
      draft.settings.players.last?.balance == 3805 && draft.settings.players.last?.buy == 3805)
    draft.resize(2)
    draft.setAll(2350)
    draft.resize(6)
    try check(draft.settings.players.allSatisfy { $0.buy == 2350 && $0.balance == 2350 })
    draft.setChips(2350, for: 1)
    try check(draft.canRestore)
    draft.restoreIndividual()
    try check(!draft.canRestore && draft.settings.players[5].balance == 3805)
    draft.settings.button = 5
    draft.remove(1)
    try check(draft.settings.button == 4 && draft.settings.players[4].name == "阿六")
    draft.resize(6)
    try check(Set(draft.settings.players.map(\.id)).count == 6)
    for index in stride(from: 5, through: 2, by: -1) { draft.settings.move(index, by: -1) }
    draft.settings.button = 0
    draft.setAll(2350)
    draft.setChips(0, for: 2)
    try check(draft.problem != nil)
    table.start(draft.settings)
    try check(table.error != nil && table.game == nil)
    table.error = nil
    draft.setChips(120, for: 2)
    draft.resize(2)
    draft.settings.players[0].name = "小王"
    draft.settings.players[1].name = " 小王 "
    try check(draft.problem != nil)
    draft.settings.players[1].name = "阿明"
    draft.settings.small = 10
    try check(draft.problem != nil)
    draft.settings.small = 5
    draft.setChips(500, for: 0)
    draft.settings.move(0, by: -1)
    try check(draft.problem == nil && draft.settings.button == 1)
    table.configure(draft.settings)
    table = TableStore(file: url)
    try check(table.config == draft.settings)
    table.start(table.config)
    try check(table.config.players.map(\.buy) == [2350, 500] && table.hand?.stacks == [2350, 500])
    try check(table.game?.turn?.seat == 1 && table.game?.sb == 1 && table.game?.bb == 0)
    try check(table.game?.players.map(\.stack) == [2340, 495])
    try await act(table, .call(1), .call(0), .deal)
    for street in 1...3 {
      try check(table.game?.street == street && table.game?.turn?.seat == 0)
      try check(table.config.button == 1 && table.nextHandPreview == nil)
      try await act(table, .call(0), .call(1))
      if street < 3 { try await act(table, .deal) }
    }
    try await act(table, .pay([[1]]))
    try check(
      table.nextHandPreview?.button == 0 && table.nextHandPreview?.preview()?.turn?.seat == 0)
    table.nextHand()
    try check(table.config.button == 0 && table.game?.turn?.seat == 0)
    try check(table.game?.sb == 0 && table.game?.bb == 1 && table.hand?.stacks == [2340, 510])
  }

  static func physical(_ url: URL) async throws {
    var table = TableStore(file: url)
    var setup = table.config
    setup.add()
    setup.add()
    setup.players[1].paused = true
    table.begin(setup, left: [])
    try check(table.game?.sb == 2 && table.game?.bb == 3 && table.hand?.deck == nil)
    let saved = try Data(contentsOf: url)
    table.perform(.call(3))
    try check(table.error != nil && table.hand?.actions.isEmpty == true)
    try check(Data(contentsOf: url) == saved)
    table.error = nil
    try await act(table, .call(0), .call(2))
    table = TableStore(file: url)
    try check(table.game?.turn?.seat == 3 && table.undoEntries.count == 2)
    table.rewind(2)
    try check(table.game?.players.map(\.stack) == [1000, 0, 995, 990])
    try await act(table, .call(0), .call(2), .call(3), .deal)
    table.rewind(1)
    try check(!table.canUndo && table.game?.street == 1 && table.game?.turn?.seat == 2)
    try await act(table, .raise(2, to: 20), .fold(3), .fold(0), .pay([[2]]))
    table = TableStore(file: url)
    try check(table.settled.players.map(\.balance) == [990, 1000, 1020, 990])
    table.rewind(1)
    try check(table.game?.phase == .settle && table.game?.pots?.refunds == [0, 0, 20, 0])
    try await act(table, .pay([[2]]))
    var next = table.settled
    let left = next.players.removeFirst()
    next.players[1].balance += 100
    next.players[1].buy += 100
    table.begin(next, left: [left])
    table = TableStore(file: url)
    try check(table.number == 2 && !table.canUndo && table.left == [left])
    try check(table.config.players.map(\.buy) == [1000, 1100, 1000])
    try check(table.hand?.stacks == [0, 1120, 990])
    // Former BB becomes the dealer when this table drops to two active seats.
    try check(table.config.button == 2 && table.game?.sb == 2 && table.game?.bb == 1)
    try await act(table, .fold(2), .pay([[1]]))
    table.nextHand()
    try check(table.number == 3 && table.config.button == 1 && table.game?.bb == 2)
    table.finish()
    table = TableStore(file: url)
    try check(table.closed && table.number == 2 && table.hand == nil)
    try check(table.config.players.map(\.balance) == [1000, 1125, 985])
    table.reset()
    try check(!table.closed && table.left.isEmpty && table.history.isEmpty && table.number == 0)
    let records = try await TableStore(file: url).archives().records
    try check(records.count == 1 && records[0].number == 2)
    try check(records[0].left == [left] && records[0].players.map(\.balance) == [1000, 1125, 985])
    try check(records[0].log.last == "本手作废，退回全部投入")
    try check(records[0].log.contains(where: { $0.contains("补码 100") }))
  }

  static func archive(_ url: URL) async throws {
    var table = TableStore(file: url)
    try check(try await table.archives().records.isEmpty)
    var setup = table.config
    setup.digital = true
    table.start(setup)
    table.peek(0)
    table.open(.instructions, angle: 180)
    try check(table.panel == nil)
    table.cover()
    let before = try Data(contentsOf: url)
    for panel in [Panel.help, .history, .archives, .instructions] {
      table.open(panel, angle: 180)
      try check(table.panel == panel && table.angle == 180)
      table.close()
    }
    try check(try Data(contentsOf: url) == before && table.angle == 0)
    try await act(table, .raise(0, to: 1000), .call(1), .show)
    let winners = table.game!.winners
    try await act(table, .pay(winners))
    let balances = table.settled.players
    table.finish()
    table = TableStore(file: url)
    let closed = try await table.archives().records
    try check(closed.count == 1 && closed[0].players == balances && closed[0].endedAt != nil)
    try check(closed[0].log.contains { $0.hasPrefix("公共牌 · ") })
    try check(closed[0].log.contains { $0.hasPrefix("摊牌 · ") })
    let directory = url.appendingPathExtension("history")
    // Simulate a full/unwritable archive. Never replace the closed save on error.
    let saved = try Data(contentsOf: url)
    try Data().write(to: directory)
    table.reset()
    try check(table.error != nil && table.closed && (try Data(contentsOf: url)) == saved)
    try FileManager.default.removeItem(at: directory)
    table = TableStore(file: url)
    table.reset()
    let record = directory.appending(path: closed[0].id + ".json")
    let json = try String(contentsOf: record, encoding: .utf8)
    for field in ["deck", "hand", "peek", "actions", "shown"] {
      try check(!json.contains("\"\(field)\""))
    }
    // Power loss between the archive and the new table. Retrying is idempotent.
    try saved.write(to: url)
    table = TableStore(file: url)
    try check(try await table.archives().records.count == 1)
    table.reset()
    table.start(table.config)
    try await act(table, .fold(0), .pay([[1]]))
    table.finish()
    table.reset()
    table = TableStore(file: url)
    let records = try await table.archives().records
    try check(records.count == 2 && records[1].id == closed[0].id && records[1].players == balances)
    try check(records[0].number == 1 && records[0].players.map(\.balance) == [995, 1005])
    try check(!records[0].log.contains(where: { $0.hasPrefix("摊牌") }))
    try Data("invalid".utf8).write(to: directory.appending(path: "invalid.json"))
    let index = try await table.archives()
    try check(index.unreadable == 1 && index.records.count == 2)
    // A closed v1 table from before archiving has no date or identifier.
    var legacy = try JSONSerialization.jsonObject(with: saved) as! [String: Any]
    legacy["endedAt"] = nil
    legacy["archiveID"] = nil
    try JSONSerialization.data(withJSONObject: legacy).write(to: url)
    table = TableStore(file: url)
    try check(table.closed)
    table.reset()
    let migrated = try await TableStore(file: url).archives().records
    try check(migrated.count == 3 && migrated.last?.log == closed[0].log)
  }

  static func privacy(_ url: URL) async throws {
    var table = TableStore(file: url)
    var setup = table.config
    setup.digital = true
    table.start(setup)
    let original = try Data(contentsOf: url)
    table.peek(0)
    let cards = table.peekCards
    table.peek(1)
    table.perform(.call(0))
    try check(cards.count == 2 && table.peekCards == cards && table.peekSeat == 0)
    try check(table.hand?.actions.isEmpty == true && Data(contentsOf: url) == original)
    table = TableStore(file: url)
    try check(table.peekSeat == nil && table.peekCards.isEmpty)
    table.peek(0)
    try check(table.peekCards == cards)
    table.cover()
    try check(table.peekSeat == nil && table.peekCards.isEmpty)
    try await act(table, .call(0), .call(1))
    try check(!table.canUndo && table.game?.board.count == 3)
    try await act(table, .raise(1, to: 990), .call(0))
    try check(!table.canUndo && table.game?.phase == .reveal)
    try await act(table, .show)
    table = TableStore(file: url)
    table.rewind(1)
    try check(!table.canUndo && table.game?.shown[0] == cards)
    let winners = table.game?.winners ?? []
    try await act(table, .pay(winners))
    try check(table.settled.players.map(\.balance).reduce(0, +) == 2000)
    table.rewind(1)
    try check(!table.canUndo && table.game?.phase == .settle && table.game?.winners == winners)
  }

  static func shortBlind(_ url: URL) async throws {
    let table = TableStore(file: url)
    var setup = table.config
    setup.players[1] = Player(id: 1, start: 3)
    table.start(setup)
    try check(table.game?.phase == .deal && table.game?.turn == nil)
    try check(!table.history.contains { $0.hasPrefix("公共牌 · ") })
    var digital = setup
    digital.digital = true
    let auto = TableStore(file: url.appendingPathExtension("digital"))
    auto.start(digital)
    try check(auto.game?.phase == .reveal && auto.game?.board.count == 5)
    let board = auto.game!.boardLog
    try check(auto.history.last == board)
    try await act(auto, .show)
    try await act(auto, .pay(auto.game!.winners))
    auto.finish()
    auto.reset()
    let log = try await auto.archives().records.first?.log
    try check(log?.filter { $0.hasPrefix("公共牌 · ") } == [board])
    try await act(table, .deal, .pay([[0]]))
    table.nextHand()
    try check(table.number == 1 && table.panel == .between)
    var next = table.settled
    try check(next.players.map(\.balance) == [1003, 0])
    next.players[1].balance += 100
    next.players[1].buy += 100
    table.begin(next, left: [])
    try check(table.number == 2 && table.hand?.stacks == [1003, 100])
    try check(table.config.players[1].buy == 103 && table.panel == nil)
    // Even a valid second tap from the next seat must not slip through.
    table.perform(.call(1))
    table.perform(.call(0))
    try check(table.error == nil && table.game?.turn?.seat == 0)
    try check(TableStore(file: url).hand?.actions.count == 1)
  }

  static func storageFailure(_ url: URL) throws {
    let broken = Data("invalid save".utf8)
    try broken.write(to: url)
    let corrupted = TableStore(file: url)
    corrupted.start(corrupted.config)
    try check(corrupted.loadFailed && corrupted.game == nil && Data(contentsOf: url) == broken)
    let unwritable = TableStore(file: url.appending(path: "blocked.json"))
    unwritable.start(unwritable.config)
    try check(unwritable.error != nil && unwritable.game == nil && unwritable.number == 0)
  }

  static func main() async {
    do {
      let work = URL(filePath: CommandLine.arguments[1], directoryHint: .isDirectory)
      try betting()
      try payouts()
      try electronicCards()
      print("PASS  Apple ABI, betting, pots and private cards")
      try await soundEffects(work.appending(path: "audio.json"))
      print("PASS  Audio files, committed actions, mute, auto-deal and silent recovery")
      try await opening(work.appending(path: "opening.json"))
      print("PASS  Setup, individual stacks, heads-up order and next dealer preview")
      try await physical(work.appending(path: "physical.json"))
      try await shortBlind(work.appending(path: "short.json"))
      print("PASS  Physical play, undo, top-ups, pauses, departures and dealer rotation")
      try await privacy(work.appending(path: "digital.json"))
      try await archive(work.appending(path: "archive.json"))
      print(
        "PASS  Table history, old saves, read-only panels, interrupted and failed archive writes")
      try storageFailure(work.appending(path: "broken.json"))
      print("PASS  Digital play, reveal boundaries, recovery and write failures")
    } catch {
      print("FAIL  \(error)")
      exit(EXIT_FAILURE)
    }
  }
}

import Foundation

let streets = ["翻牌前", "翻牌", "转牌", "河牌"]
let ranks = ["高牌", "一对", "两对", "三条", "顺子", "同花", "葫芦", "四条", "同花顺"]
let cardFaces = ["2", "3", "4", "5", "6", "7", "8", "9", "10", "J", "Q", "K", "A"]
let suits = ["♠", "♥", "♦", "♣"]
func cardLabel(_ value: Int) -> String { suits[value / 13] + cardFaces[value % 13] }
func fmt(_ n: Int) -> String { n.formatted(.number.locale(Locale(identifier: "en_US"))) }

enum Phase: String, Decodable { case betting, deal, reveal, settle, complete }

struct GamePlayer: Decodable {
  let stack: Int
  let live: Bool
  let paid, round: Int
  let acted: Int?
}
struct Choices: Decodable {
  let seat, call, min, max: Int
  let block: String?
}
struct Pot: Decodable {
  let amount: Int
  let eligible: [Int]
}
struct Split: Decodable {
  let pots: [Pot]
  let refunds: [Int]
}
struct GameView: Decodable {
  let players: [GamePlayer]
  let sb, bb: Int
  let phase: Phase
  let street, high, step: Int
  let turn: Choices?
  let board: [Int]
  let pots: Split?
  let winners: [[Int]]
  let shown: [[Int]?]
  let ranks: [Int?]
  let awards: [Int]
  let runout: Bool
  var boardLog: String { "公共牌 · " + board.map(cardLabel).joined(separator: " ") }
}

enum Action: Codable {
  case fold(Int)
  case call(Int)
  case raise(Int, to: Int)
  case deal, show
  case pay([[Int]])
  private enum Kind: String, Codable { case fold, call, raise, deal, show, pay }
  private enum Key: CodingKey { case type, seat, to, picks }
  init(from decoder: any Decoder) throws {
    let c = try decoder.container(keyedBy: Key.self)
    switch try c.decode(Kind.self, forKey: .type) {
    case .fold: self = .fold(try c.decode(Int.self, forKey: .seat))
    case .call: self = .call(try c.decode(Int.self, forKey: .seat))
    case .raise:
      self = .raise(try c.decode(Int.self, forKey: .seat), to: try c.decode(Int.self, forKey: .to))
    case .pay: self = .pay(try c.decode([[Int]].self, forKey: .picks))
    case .deal: self = .deal
    case .show: self = .show
    }
  }
  func encode(to encoder: any Encoder) throws {
    var c = encoder.container(keyedBy: Key.self)
    let kind: Kind
    switch self {
    case .fold(let s):
      kind = .fold
      try c.encode(s, forKey: .seat)
    case .call(let s):
      kind = .call
      try c.encode(s, forKey: .seat)
    case .raise(let s, let to):
      kind = .raise
      try c.encode(s, forKey: .seat)
      try c.encode(to, forKey: .to)
    case .pay(let picks):
      kind = .pay
      try c.encode(picks, forKey: .picks)
    case .deal: kind = .deal
    case .show: kind = .show
    }
    try c.encode(kind, forKey: .type)
  }
}
struct TableError: LocalizedError {
  let message: String
  init(_ message: String) { self.message = message }
  var errorDescription: String? { message }
}

struct Hand: Codable {
  let stacks: [Int]
  let button, small, big: Int
  let deck: [Int]?
  var actions: [Action] = []

  private func read<T: Decodable>(_ seat: Int32, as: T.Type) throws -> T {
    let request = String(decoding: try JSONEncoder().encode(self), as: UTF8.self)
    let ptr = request.withCString { stackon_replay($0, seat) }
    defer { stackon_free(ptr) }
    let reply = Data(bytes: ptr, count: strlen(ptr))
    let decoder = JSONDecoder()
    if let error = try? decoder.decode(String.self, from: reply) { throw TableError(error) }
    return try decoder.decode(T.self, from: reply)
  }
  func replay() throws -> GameView { try read(-1, as: GameView.self) }
  func peek(_ seat: Int) throws -> [Int] {
    guard stacks.indices.contains(seat) else { throw TableError("座位不存在") }
    return try read(Int32(seat), as: [Int].self)
  }
  func applying(_ action: Action) -> Hand {
    var copy = self
    copy.actions.append(action)
    return copy
  }
}

import SwiftUI

private struct Example: Decodable {
  let rank: Int
  let royal: Bool?
  let cards: [Int]
  let rule: String

  var name: String { royal == true ? "皇家同花顺" : ranks[rank] }

  static let all: [Self] = {
    guard let url = Bundle.main.url(forResource: "hand-rankings", withExtension: "json"),
      let data = try? Data(contentsOf: url),
      let rows = try? JSONDecoder().decode([Self].self, from: data),
      rows.count == 10
    else { return [] }
    return rows
  }()
}

/// Lay out five hands in each column on a landscape iPad. A portrait table
/// keeps one uninterrupted reading order. Small phones can scroll vertically.
struct Rankings: View {
  let width, height: CGFloat

  var body: some View {
    let split = width >= 600
    let columnWidth = split ? (width - 42) / 2 : width
    let rows: CGFloat = split ? 5 : 10
    // Each row is 1.4 card widths tall with two 0.12 margins and a hairline.
    let card = min(columnWidth * 0.116, max(29, floor((height / rows - 1) / 1.64)))
    if Example.all.isEmpty {
      Text((["皇家同花顺"] + ranks.reversed()).joined(separator: " ＞ "))
    } else if split {
      HStack(spacing: 20) {
        column(0..<5, card: card)
        Rectangle().fill(TableTheme.brass.opacity(0.55)).frame(width: 1)
        column(5..<10, card: card)
      }.fixedSize(horizontal: false, vertical: true)
    } else {
      column(0..<10, card: card)
    }
  }

  private func column(_ range: Range<Int>, card: CGFloat) -> some View {
    let font = max(15, min(card * 0.42, 27))
    return VStack(spacing: 0) {
      ForEach(range, id: \.self) { i in
        let item = Example.all[i]
        HStack(spacing: card * 0.16) {
          Text(String(format: "%02d", i + 1))
            .font(.custom("Georgia-Bold", fixedSize: font * 0.80))
            .monospacedDigit().foregroundStyle(TableTheme.gold)
          Text(item.name)
            .font(TableTheme.font(font))
            .lineLimit(1).minimumScaleFactor(0.68)
            .shadow(color: .black, radius: 1, y: 1)
          Spacer(minLength: 0)
          HStack(spacing: card * 0.085) {
            ForEach(item.cards, id: \.self) { value in
              GuideCard(value: value, width: card)
            }
          }
        }
        .padding(.vertical, card * 0.12)
        .accessibilityElement(children: .combine)
        .accessibilityHint(item.rule)
        .accessibilitySortPriority(Double(10 - i))
        if i != range.upperBound - 1 {
          Divider().overlay(TableTheme.brass.opacity(0.42))
        }
      }
    }.frame(maxWidth: .infinity)
  }
}

private struct GuideCard: View {
  let value: Int
  let width: CGFloat

  var body: some View {
    let suit = value / 13
    let face = cardFaces[value % 13]
    let corner = Text(verbatim: face)
      .font(.custom("Georgia-Bold", fixedSize: width * 0.40))
      .padding(.horizontal, width * 0.08)
      .padding(.vertical, width * 0.02)
    let paper = RoundedRectangle(cornerRadius: width * 0.10, style: .continuous)
    Text(verbatim: suits[suit])
      .font(.custom("Georgia", fixedSize: width * 0.62))
      .offset(y: -width * 0.02)
      .frame(width: width, height: width * 1.4)
      .overlay(alignment: .topLeading) { corner }
      .overlay(alignment: .bottomTrailing) { corner.rotationEffect(.degrees(180)) }
      .foregroundStyle(
        suit == 1 || suit == 2 ? Color(red: 0.73, green: 0.08, blue: 0.08) : Color(white: 0.09)
      )
      .background {
        paper.fill(
          LinearGradient(
            colors: [.white, Color(red: 1, green: 0.98, blue: 0.91)],
            startPoint: .topLeading, endPoint: .bottomTrailing)
        )
        .overlay { paper.strokeBorder(.white.opacity(0.85)) }
        .shadow(color: .black.opacity(0.85), radius: 2, y: 2)
      }
      .accessibilityElement(children: .ignore)
      .accessibilityLabel(["黑桃", "红心", "方块", "梅花"][suit] + face)
  }
}

struct ComparisonRules: View {
  var body: some View {
    VStack(alignment: .leading, spacing: 10) {
      Text("怎么比牌").font(TableTheme.font(21)).foregroundStyle(TableTheme.gold)
      Text("从两张底牌和五张公共牌中选最强的五张。可以只用公共牌。花色不分大小，最佳五张相同就平分共同赢得的底池。")
      ForEach(Example.all.indices, id: \.self) { i in
        let example = Example.all[i]
        Text("\(Text(example.name).foregroundStyle(TableTheme.gold))　\(example.rule)")
      }
      Text("顺子里 A 可大可小。10 J Q K A 最大，A 2 3 4 5 最小，不能跨过 A 连成顺子。")
    }.fixedSize(horizontal: false, vertical: true)
  }
}

extension TableRecord {
  var dateLabel: String {
    guard let endedAt else { return "旧版牌局" }
    return endedAt.formatted(
      .dateTime.year().month().day().hour().minute().locale(Locale(identifier: "zh_CN")))
  }

  var caption: String {
    let mode = digital ? "电子牌" : "实体牌"
    return "\(dateLabel) · \(mode) · \(number) 手"
  }
}

struct ArchiveList: View {
  let store: TableStore
  @Binding var selected: TableRecord?
  @State private var index: ArchiveIndex?
  @State private var failed = false

  var body: some View {
    Group {
      if let index {
        if index.unreadable > 0 {
          Text("有 \(index.unreadable) 桌暂时无法读取，原记录已保留。").foregroundStyle(.orange)
        }
        if index.records.isEmpty && index.unreadable == 0 {
          VStack(spacing: 10) {
            Image(systemName: "clock.arrow.circlepath").font(.largeTitle).foregroundStyle(
              TableTheme.gold)
            Text("暂无历史牌局").font(.headline)
            Text("结束本桌后，可在这里查看结算和每手记录。").font(.subheadline)
          }.multilineTextAlignment(.center).padding(.vertical, 20)
        }
        LazyVStack(spacing: 12) {
          ForEach(index.records) { record in
            Button {
              selected = record
            } label: {
              HStack {
                VStack(alignment: .leading, spacing: 7) {
                  Text(record.caption).font(.headline).foregroundStyle(TableTheme.gold)
                  Text((record.players + record.left).map(\.name).joined(separator: "、"))
                    .font(.body).lineLimit(2)
                  Text("结束时盲注 \(fmt(record.small)) / \(fmt(record.big))")
                    .font(.subheadline).foregroundStyle(TableTheme.ivory.opacity(0.8))
                }.multilineTextAlignment(.leading)
                Spacer()
                Image(systemName: "chevron.right").foregroundStyle(TableTheme.gold)
              }
              .padding(14)
              .background(.black.opacity(0.28), in: RoundedRectangle(cornerRadius: 13))
              .overlay { RoundedRectangle(cornerRadius: 13).stroke(TableTheme.brass.opacity(0.6)) }
              .contentShape(Rectangle())
            }.buttonStyle(.plain)
          }
        }
      } else if failed {
        Text("暂时无法读取历史牌局，请稍后再试。")
      } else {
        ProgressView("正在读取牌局")
      }
    }.task {
      do { index = try await store.archives() } catch { failed = true }
    }
  }
}

/// The original v1 log has a numbered dealer line at the start of each hand.
struct HandLog: View {
  private struct Section: Identifiable {
    let id: Int
    let title: String
    var lines: [String] = []
  }
  private let hands: [Section]
  @State private var expanded: Set<Int>

  init(entries: [String]) {
    var groups: [Section] = []
    for (index, line) in entries.enumerated() {
      if line.hasPrefix("第 "), line.contains(" 手 · 庄家 ") {
        groups.append(Section(id: index, title: line))
      } else {
        if groups.isEmpty { groups.append(Section(id: index, title: "开桌")) }
        groups[groups.count - 1].lines.append(line)
      }
    }
    hands = groups.reversed()
    _expanded = State(initialValue: Set(hands.prefix(1).map(\.id)))
  }

  var body: some View {
    LazyVStack(alignment: .leading, spacing: 8) {
      ForEach(hands) { hand in
        // One child per hand keeps repeated line indices local to each section.
        VStack(alignment: .leading, spacing: 8) {
          let visible = expanded.contains(hand.id)
          Button {
            if visible { expanded.remove(hand.id) } else { expanded.insert(hand.id) }
          } label: {
            HStack {
              VStack(alignment: .leading, spacing: 5) {
                Text(verbatim: hand.title).font(.headline).foregroundStyle(TableTheme.gold)
                if !visible, let last = hand.lines.last {
                  Text(verbatim: last).font(.subheadline).lineLimit(2)
                }
              }.multilineTextAlignment(.leading)
              Spacer()
              Image(systemName: visible ? "chevron.up" : "chevron.down")
            }.frame(minHeight: 44).contentShape(Rectangle())
          }
          .buttonStyle(.plain)
          .accessibilityValue(visible ? "已展开" : "已收起")
          if visible {
            ForEach(hand.lines.indices, id: \.self) { i in
              Text(verbatim: hand.lines[i])
                .fixedSize(horizontal: false, vertical: true)
                .padding(.leading, 9)
            }
          }
          Divider().overlay(TableTheme.brass.opacity(0.55))
        }
      }
    }.monospacedDigit()
  }
}

#Preview("牌型大小") {
  ScrollView { Rankings(width: 1000, height: 560).padding() }
    .background(.black).foregroundStyle(TableTheme.ivory)
}

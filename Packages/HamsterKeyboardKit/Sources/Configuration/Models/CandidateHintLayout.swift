//
//  CandidateHintLayout.swift
//
//  候选文字的提示（粤拼、越南语、台语、释义……）显示在哪里：上方、旁边、下方
//

import Foundation

/// 候选栏布局。写作「上方 / 旁边 / 下方」，例如 `jyutping / none / vietnamese+taigi, meaning.en`：
/// 逗号分隔各行，加号连接同一行中的几种提示。波浪号用空格连接；`meaning.ja|meaning.en` 算一种：没有日语的词显示英语。
/// 末尾加 `/ first` 时，下方的提示只在首选显示，`/ first 3` 为前三个；再加 `alone` 时其他候选只有字。
/// 多条规则用 then 连接，first 后的数字从第一个候选开始数。
/// 提示的种类由 RIME 的 Lua 滤镜（vn_jyutping_combined）给出，应用不限定有哪些种类
public struct CandidateHintLayout: Hashable {
  public typealias Place = WritableKeyPath<Places, [Row]>
  public typealias Row = [Item]

  public struct Item: Hashable {
    /// `a|b` 中的各种提示
    var kinds: [String]
    var prefix = ""
    var suffix = ""
    var join: Character? = nil

    var text: String {
      (join.map(String.init) ?? "") + (prefix.isEmpty ? "" : "'\(prefix)'") + kinds.joined(separator: "|")
        + (suffix.isEmpty ? "" : "'\(suffix)'")
    }

    /// 一种提示的内容；`a|b` 为其中第一种有内容的
    func found(in hint: (String) -> String?) -> (kind: String, text: String)? {
      for kind in kinds {
        if let text = hint(kind), !text.isEmpty { return (kind, text) }
      }
      return nil
    }

    func decorated(_ text: String) -> String { prefix + text + suffix }

    var tagged: Bool { !prefix.isEmpty || !suffix.isEmpty }
    var separator: String { join == "~" ? " " : " · " }
  }

  public struct Places: Hashable {
    public var above: [Row] = []
    public var beside: [Row] = []
    public var below: [Row] = []

    var text: String {
      [above, beside, below].map { rows in
        rows.isEmpty ? "none" : rows.map { $0.map(\.text).joined() }.joined(separator: ", ")
      }.joined(separator: " / ")
    }

    /// 没有注明种类的 comment（其他方案的提示）显示的位置：下方、上方、旁边中第一个有提示的
    var placeOfOther: Place? {
      let places: [Place] = [\.below, \.above, \.beside]
      return places.first { !self[keyPath: $0].isEmpty }
    }
  }

  struct Rule: Hashable {
    var places: Places
    /// 此规则适用到第几个候选，0 为其余所有候选
    var end: Int = 0

    func range(from index: Int) -> String {
      if end == 0 { return "其他候选" }
      let start = index + 1
      return start == end ? "第\(end)个" : "第\(start)–\(end)个"
    }
  }

  private(set) var rules: [Rule]

  public init(above: [[String]] = [], beside: [[String]] = [], below: [[String]] = [], full: Int = 0, alone: Bool = false) {
    func rows(_ values: [[String]]) -> [Row] {
      values.map { row in
        row.enumerated().map { i, kind in Item(kinds: kind.components(separatedBy: "|"), join: i == 0 ? nil : "+") }
      }
    }
    let places = Places(above: rows(above), beside: rows(beside), below: rows(below))
    rules = full > 0 ? Self.shortRules(places, end: full, alone: alone) : [Rule(places: places)]
  }

  private static let kindPattern = #"[a-z][a-z0-9_]*(?:\.[a-z0-9_]+)*"#
  private static let quote = #"'([^=;,/+:|~'$()\r\n\u000B\f\u0085\u2028\u2029]+)'"#
  private static let item = try! NSRegularExpression(
    pattern: "^(?:\(quote)[ \\t]*)?(\(kindPattern)(?:[ \\t]*\\|[ \\t]*\(kindPattern))*)(?:[ \\t]*\(quote))?$")
  private static let ruleSeparator = try! NSRegularExpression(pattern: #"'[^']*'|[ \t]+then[ \t]+"#)
  private static let firstPattern = #"^first(?:[ \t]+([1-9][0-9]*))?$"#
  private static let lineBreaks = CharacterSet(charactersIn: "\r\n\u{000B}\u{000C}\u{0085}\u{2028}\u{2029}")

  private static func trim(_ text: String) -> String { text.trimmingCharacters(in: CharacterSet(charactersIn: " \t")) }

  /// 格式有误时返回 nil，使用默认布局
  public init?(_ text: String) {
    guard text.rangeOfCharacter(from: Self.lineBreaks) == nil else { return nil }
    var pieces: [String] = [], start = text.startIndex
    for match in Self.ruleSeparator.matches(in: text, range: NSRange(text.startIndex..., in: text)) {
      guard let range = Range(match.range, in: text), text[range].first != "'" else { continue }
      pieces.append(String(text[start..<range.lowerBound]))
      start = range.upperBound
    }
    pieces.append(String(text[start...]))
    if pieces.count == 1 {
      var fields = text.components(separatedBy: "/")
      if fields.count == 4 {
        let last = Self.trim(fields.removeLast())
        let alone = last.hasSuffix(" alone")
        guard let end = Self.readEnd(alone ? String(last.dropLast(6)) : last),
              let places = Self.readPlaces(fields) else { return nil }
        rules = Self.shortRules(places, end: end, alone: alone)
        return
      }
    }

    var parsed: [Rule] = [], previous = 0
    for (index, piece) in pieces.enumerated() {
      if index == pieces.count - 1 {
        guard let places = Self.readPlaces(piece.components(separatedBy: "/")) else { return nil }
        parsed.append(Rule(places: places))
      } else {
        let fields = piece.components(separatedBy: ":")
        guard fields.count == 2, let end = Self.readEnd(fields[0]), end > previous,
              let places = Self.readPlaces(fields[1].components(separatedBy: "/")) else { return nil }
        parsed.append(Rule(places: places, end: end))
        previous = end
      }
    }
    rules = parsed
  }

  private static func readEnd(_ raw: String) -> Int? {
    let text = trim(raw)
    guard text.range(of: firstPattern, options: .regularExpression) != nil else { return nil }
    return text == "first" ? 1 : Int(trim(String(text.dropFirst(5))))
  }

  private static func readPlaces(_ fields: [String]) -> Places? {
    guard fields.count == 3, let above = readRows(fields[0]), let beside = readRows(fields[1]),
          let below = readRows(fields[2]) else { return nil }
    return Places(above: above, beside: beside, below: below)
  }

  private static func readRows(_ raw: String) -> [Row]? {
    if trim(raw) == "none" { return [] }
    var rows: [Row] = []
    for line in raw.components(separatedBy: ",") {
      let items = line.split(omittingEmptySubsequences: false) { $0 == "+" || $0 == "~" }
      let joins = line.filter { $0 == "+" || $0 == "~" }
      var row: Row = []
      for (join, rawItem) in zip([nil] + joins.map(Optional.some), items) {
        let text = trim(String(rawItem))
        guard let match = item.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) else { return nil }
        func group(_ index: Int) -> String {
          Range(match.range(at: index), in: text).map { String(text[$0]) } ?? ""
        }
        let prefix = group(1), suffix = group(3)
        let kinds = group(2).components(separatedBy: "|").map(trim)
        guard prefix.unicodeScalars.count <= 12, suffix.unicodeScalars.count <= 12, !kinds.contains("none") else { return nil }
        row.append(Item(kinds: kinds, prefix: prefix, suffix: suffix, join: join))
      }
      if row.isEmpty { return nil }
      rows.append(row)
    }
    return rows
  }

  private static func shortRules(_ places: Places, end: Int, alone: Bool) -> [Rule] {
    [Rule(places: places, end: end), Rule(places: alone ? Places() : Places(above: places.above, beside: places.beside))]
  }

  /// 其他候选没有任何提示，只有字，或只保留上方和旁边的提示
  var short: (end: Int, alone: Bool)? {
    guard rules.count == 2 else { return nil }
    let first = rules[0], other = rules[1].places
    if other == Places(above: first.places.above, beside: first.places.beside) { return (first.end, false) }
    return other == Places() ? (first.end, true) : nil
  }

  public var text: String {
    func first(_ end: Int) -> String { end == 1 ? "first" : "first \(end)" }
    if let short {
      return "\(rules[0].places.text) / \(first(short.end))" + (short.alone ? " alone" : "")
    }
    return rules.map { ($0.end == 0 ? "" : "\(first($0.end)): ") + $0.places.text }.joined(separator: " then ")
  }

  func rule(at place: Int) -> Rule {
    rules.first { $0.end == 0 || place < $0.end } ?? rules[rules.count - 1]
  }

  func rowCount(at place: Place) -> Int {
    rules.map { $0.places[keyPath: place].count }.max() ?? 0
  }

  /// 某个候选显示的内容。行数不变，所以候选文字保持在同一高度
  func places(at index: Int) -> Places {
    padded(rule(at: index).places)
  }

  private func padded(_ places: Places) -> Places {
    let above = Array(repeating: Row(), count: rowCount(at: \.above) - places.above.count)
    let below = Array(repeating: Row(), count: rowCount(at: \.below) - places.below.count)
    return Places(above: above + places.above, beside: places.beside, below: places.below + below)
  }

  /// 候选文字上下的提示行数
  public var hintRows: Int { rowCount(at: \.above) + rowCount(at: \.below) }

  static func joined(_ row: Row, text: (Item) -> String?) -> String {
    row.reduce(into: "") { result, item in
      if let text = text(item), !text.isEmpty { result += (result.isEmpty ? "" : item.separator) + text }
    }
  }

  func rows(at place: Place, for index: Int, hint: (String) -> String?) -> [String] {
    places(at: index)[keyPath: place].map { row in Self.joined(row) { item in item.found(in: hint).map { item.decorated($0.text) } } }
  }

  public func rows(for hints: [String: String], place: Int) -> [String] {
    let beside = rows(at: \.beside, for: place) { hints[$0] }.filter { !$0.isEmpty }.joined(separator: " · ")
    let word = [hints["word"] ?? "", beside].filter { !$0.isEmpty }.joined(separator: " ")
    return rows(at: \.above, for: place) { hints[$0] } + [word] + rows(at: \.below, for: place) { hints[$0] }
  }

  func alternatives(at place: Place) -> [[String]] {
    rules.flatMap { $0.places[keyPath: place].flatMap { $0.map(\.kinds) } }
      .reduce(into: []) { if !$0.contains($1) { $0.append($1) } }
  }

  public func kinds(at place: Place) -> [String] {
    alternatives(at: place).joined()
      .reduce(into: []) { if !$0.contains($1) { $0.append($1) } }
  }

  func toggled(_ kind: String, at place: Place) -> Self {
    let removing = kinds(at: place).contains(kind)
    var result = self
    for index in rules.indices {
      let places = rules[index].places
      if removing {
        result.rules[index].places[keyPath: place] = places[keyPath: place].compactMap { row in
          var items = row.compactMap { item -> Item? in
            var kept = item
            kept.kinds.removeAll { $0 == kind }
            return kept.kinds.isEmpty ? nil : kept
          }
          if items.isEmpty { return nil }
          items[0].join = nil
          return items
        }
      } else if index == 0 || (place != \.below && places != Places()) {
        result.rules[index].places[keyPath: place].append([Item(kinds: [kind])])
      }
    }
    return result
  }

  func resolving(_ kind: String, to replacement: String) -> Self {
    var result = self
    let places: [Place] = [\.above, \.beside, \.below]
    for index in rules.indices {
      for place in places {
        result.rules[index].places[keyPath: place] = rules[index].places[keyPath: place].map { row in
          row.map { item in
            var resolved = item
            resolved.kinds = item.kinds.map { $0 == kind ? replacement : $0 }
            return resolved
          }
        }
      }
    }
    return result
  }

  func retainingRows(above: [Int], below: [Int]) -> Self {
    var result = self
    for index in rules.indices {
      let places = padded(rules[index].places)
      result.rules[index].places = Places(above: above.map { places.above[$0] }, beside: places.beside, below: below.map { places.below[$0] })
    }
    return result
  }
}

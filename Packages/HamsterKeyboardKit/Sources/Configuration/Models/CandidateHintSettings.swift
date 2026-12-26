//
//  CandidateHintSettings.swift
//
//  候选文字的提示（粤拼、越南语、台语、释义……）显示在哪里：上方、旁边、下方
//

import Foundation
import HamsterKit

/// 候选栏布局的设置：有哪些提示、哪些布局、现在使用哪一个。
/// 都来自配置文件；在手机上选择的布局与释义语言单独保存，键盘与应用都可以修改，互不覆盖
public struct CandidateHintSettings {
  /// 名称列表中的一项，写作 `jyutping 粤拼`
  public struct Named: Hashable {
    public let id: String
    public let name: String
  }

  public static let didChange = Notification.Name("CandidateHintSettings.didChange")

  /// `meaning` 的内容按语言分为 `meaning.en`、`meaning.id` 等
  static let meaning = "meaning"

  private static let layoutKey = "candidateHints.layout"
  private static let mineKey = "candidateHints.mine"
  private static let languageKey = "candidateHints.dictLang"

  public let kinds: [Named]
  public let dictLangs: [Named]
  public let configured: CandidateHintLayout
  /// 布局列表中的样例：候选文字与它的各种提示，写作 `能力, jyutping:nang4 lik6, …`
  let sample: CandidateSuggestion
  private let presets: [CandidateHintLayout]
  /// 布局的名称，如「学日语」；自己搭配的布局没有
  private let names: [CandidateHintLayout: String]
  private let configuredLang: String?

  /// 配置中与布局有关的文字。解析它们（一百多个布局，每个都用正则表达式）需要几毫秒，而候选栏每按一键要读取几百次：
  /// 2026-12-26 的版本每键因此停顿约一秒。文字不变时使用上次的结果
  private struct Source: Equatable {
    let kinds, dictLangs, dictLang, sample, hints, layouts: String?

    init(_ toolbar: KeyboardToolbarConfiguration?) {
      kinds = toolbar?.candidateHintKinds
      dictLangs = toolbar?.candidateDictLangs
      dictLang = toolbar?.candidateDictLang
      sample = toolbar?.candidateSample
      hints = toolbar?.candidateHints
      layouts = toolbar?.candidateLayouts
    }
  }

  private static let lock = NSLock()
  private static var latest: (source: Source, settings: CandidateHintSettings)?
  private static var latestSaved: [String: (text: String, layout: CandidateHintLayout?)] = [:]

  public init(_ toolbar: KeyboardToolbarConfiguration?) {
    let source = Source(toolbar)
    Self.lock.lock()
    defer { Self.lock.unlock() }
    if let latest = Self.latest, latest.source == source {
      self = latest.settings
      return
    }
    self.init(parsing: toolbar)
    Self.latest = (source, self)
  }

  private init(parsing toolbar: KeyboardToolbarConfiguration?) {
    kinds = Self.named(toolbar?.candidateHintKinds ?? "jyutping 粤拼, vietnamese 越南语")
    dictLangs = Self.named(toolbar?.candidateDictLangs ?? "")
    configuredLang = toolbar?.candidateDictLang
    let parts = (toolbar?.candidateSample ?? "字").split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }
    let mark = String(CandidateSuggestion.commentLineMark)
    sample = CandidateSuggestion(
      index: 0, label: "", text: parts.first ?? "字", title: parts.first ?? "字", isAutocomplete: false,
      subtitle: parts.dropFirst().map { mark + $0 }.joined() + mark)
    let first = Self.named(layout: toolbar?.candidateHints ?? "") ?? ("", .init(above: [["jyutping"]], below: [["vietnamese"]]))
    let others = (toolbar?.candidateLayouts ?? "").split(separator: ";").compactMap { Self.named(layout: String($0)) }
    configured = first.layout
    presets = others.map(\.layout)
    names = ([first] + others).reduce(into: [:]) { names, one in if !one.name.isEmpty { names[one.layout] = one.name } }
  }

  /// 写作「学日语 = jyutping / none / meaning.ja」，名称可以省略
  private static func named(layout text: String) -> (name: String, layout: CandidateHintLayout)? {
    let parts = text.split(separator: "=", maxSplits: 1).map { $0.trimmingCharacters(in: .whitespaces) }
    guard let layout = parts.last.flatMap({ CandidateHintLayout($0) }) else { return nil }
    return (parts.count > 1 ? parts[0] : "", layout)
  }

  private static func named(_ text: String) -> [Named] {
    text.split(separator: ",").compactMap { item in
      let words = item.split(separator: " ", maxSplits: 1).map(String.init)
      return words.first.map { Named(id: $0, name: words.last ?? $0) }
    }
  }

  // MARK: - 布局

  private func saved(_ key: String) -> CandidateHintLayout? {
    guard let text = UserDefaults.hamster.string(forKey: key) else { return nil }
    Self.lock.lock()
    defer { Self.lock.unlock() }
    if let latest = Self.latestSaved[key], latest.text == text { return latest.layout }
    let layout = CandidateHintLayout(text)
    Self.latestSaved[key] = (text, layout)
    return layout
  }

  public var layout: CandidateHintLayout {
    saved(Self.layoutKey) ?? configured
  }

  /// 可切换的布局：配置文件中的、预设、自己搭配的
  public var choices: [CandidateHintLayout] {
    ([configured] + presets + [saved(Self.mineKey)].compactMap { $0 })
      .reduce(into: []) { all, layout in if !all.contains(layout) { all.append(layout) } }
  }

  /// nil 为恢复配置文件中的布局
  public func choose(_ layout: CandidateHintLayout?) {
    UserDefaults.hamster.set(layout?.text, forKey: Self.layoutKey)
    if let layout = layout, layout != configured, !presets.contains(layout) {
      UserDefaults.hamster.set(layout.text, forKey: Self.mineKey)
    }
    NotificationCenter.default.post(name: Self.didChange, object: nil)
  }

  public func chooseNext() {
    let all = choices
    choose(all[((all.firstIndex(of: layout) ?? -1) + 1) % all.count])
  }

  /// 某个位置有没有一种提示，`a|b` 中的也算
  public func shows(_ kind: String, at place: CandidateHintLayout.Place) -> Bool {
    layout.kinds(at: place).contains(kind)
  }

  /// 在某个位置增加（自成一行）或去掉一种提示，其他位置不变
  public func toggle(_ kind: String, at place: CandidateHintLayout.Place) {
    choose(layout.toggled(kind, at: place))
  }

  // MARK: - 释义语言

  public var dictLang: Named? {
    let wanted = UserDefaults.hamster.string(forKey: Self.languageKey) ?? configuredLang
    return dictLangs.first { $0.id == wanted } ?? dictLangs.first
  }

  public func choose(dictLang: Named) {
    UserDefaults.hamster.set(dictLang.id, forKey: Self.languageKey)
    NotificationCenter.default.post(name: Self.didChange, object: nil)
  }

  /// 显示时使用的布局：释义换为所选语言的释义
  var shown: CandidateHintLayout { resolved(layout) }

  func resolved(_ layout: CandidateHintLayout) -> CandidateHintLayout {
    layout.resolving(Self.meaning, to: "\(Self.meaning).\(dictLang?.id ?? "en")")
  }

  /// 配置中的默认布局改变之后，已安装的应用也改用一次，即使选择过别的；此后仍以用户选择的为准
  public func adoptDefault() {
    let key = "candidateHints.adoptedDefault"
    guard UserDefaults.hamster.string(forKey: key) != configured.text else { return }
    choose(nil)
    UserDefaults.hamster.set(configured.text, forKey: key)
  }

  public static func forget() {
    [layoutKey, mineKey, languageKey].forEach { UserDefaults.hamster.removeObject(forKey: $0) }
  }

  // MARK: - 名称

  public func name(of ids: [String]) -> String {
    ids.isEmpty ? "不显示" : ids.map { either in
      either.split(separator: "|").map { id in kinds.first { $0.id == id }?.name ?? String(id) }.joined(separator: "或")
    }.joined(separator: "、")
  }

  public func name(at place: CandidateHintLayout.Place) -> String {
    name(of: layout.alternatives(at: place).map { $0.joined(separator: "|") })
  }

  /// 释义注明语言，如「释义（English）」
  private func label(of item: CandidateHintLayout.Item) -> String {
    item.decorated(item.kinds.map { id in
      id == Self.meaning ? "\(name(of: [id]))（\(dictLang?.name ?? "")）" : name(of: [id])
    }.joined(separator: "或"))
  }

  private static let word = "候选字"

  /// 名称与行数，例如「学日语（四行）」；没有名称或名称就是行数时只有行数
  public func heading(of layout: CandidateHintLayout) -> String {
    let rows = rowCount(of: layout)
    guard let name = names[layout], name != rows else { return rows }
    return "\(name)（\(rows)）"
  }

  /// 行数包括候选文字，例如「五行」
  private func rowCount(of layout: CandidateHintLayout) -> String {
    let counts = ["一", "两", "三", "四", "五", "六", "七", "八", "九"]
    let rows = layout.hintRows
    return "\(rows < counts.count ? counts[rows] : String(rows + 1))行"
  }

  /// 从上到下每一行是什么，例如「粤拼、候选字、越南语」
  func rowLabels(of layout: CandidateHintLayout, at index: Int = 0) -> [String] {
    let places = layout.places(at: index)
    let labels = { (rows: [CandidateHintLayout.Row]) in
      rows.map { row in
        row.map { item in
          let join = item.join.map { $0 == "~" ? " " : "＋" } ?? ""
          return join + label(of: item)
        }.joined()
      }
    }
    let beside = places.beside.joined().map { "＋旁边\(label(of: $0))" }.joined()
    if let short = layout.short {
      let which = short.end == 1 ? "（仅首选）" : "（前\(short.end)个）"
      let withWord = short.alone ? which : ""
      return labels(places.above).map { $0 + withWord } + [Self.word + beside + (beside.isEmpty ? "" : withWord)]
        + labels(places.below).map { $0 + which }
    }
    let rule = layout.rule(at: index)
    let range = layout.rules.count > 1 ? "（\(rule.range(from: index))）" : ""
    return labels(places.above) + [Self.word + beside + range] + labels(places.below)
  }

  func samplePlaces(of layout: CandidateHintLayout) -> [Int] {
    layout.short == nil ? [0] + layout.rules.dropLast().map(\.end) : [0]
  }

  /// 例如「五行：粤拼／候选字／越南语／英语／印尼语」，从上到下
  public func title(of layout: CandidateHintLayout) -> String {
    let labels = samplePlaces(of: layout).map { index in
      rowLabels(of: layout, at: index).filter { !$0.isEmpty }.joined(separator: "／")
    }
    return "\(heading(of: layout))：\(labels.joined(separator: "；"))"
  }
}

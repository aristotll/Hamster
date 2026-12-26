//
//  CandidateWordCell.swift
//
//
//  Created by morse on 2023/8/19.
//

import UIKit

/**
 候选文字单元格
 */
class CandidateWordCell: UICollectionViewCell {
  public static let identifier = "CandidateWordCell"
  private var candidateSuggestion: CandidateSuggestion? = nil
  private var showIndex: Bool = false
  private var hints = CandidateHintLayout()
  private var style: CandidateBarStyle? = nil

  override init(frame: CGRect) {
    super.init(frame: frame)

    contentView.addSubview(contentStack)
    contentView.addSubview(entryButton)
    NSLayoutConstraint.activate([
      contentStack.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
      contentStack.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: CandidateSuggestion.marginOfCell / 2),
      contentStack.trailingAnchor.constraint(lessThanOrEqualTo: contentView.trailingAnchor),
      entryButton.centerYAnchor.constraint(equalTo: candidateLabel.centerYAnchor),
      entryPlace,
      entryButton.widthAnchor.constraint(equalToConstant: 20),
      entryButton.heightAnchor.constraint(equalToConstant: 40),
    ])
  }

  /// ⓘ 紧跟在候选文字之后，不另占位置
  private lazy var entryPlace = entryButton.leadingAnchor.constraint(equalTo: candidateLabel.leadingAnchor)

  /// 候选文字后面的 ⓘ：打开词条，不选择候选文字。可点的范围比图标大
  private lazy var entryButton: UIButton = {
    let button = UIButton(type: .system, primaryAction: UIAction { [weak self] _ in
      guard let texts = self?.candidateSuggestion?.textsWithEntry else { return }
      NotificationCenter.default.post(name: CandidateSuggestion.didAskForEntry, object: texts)
    })
    button.setImage(UIImage(systemName: "info.circle", withConfiguration: UIImage.SymbolConfiguration(pointSize: 9)), for: .normal)
    button.contentHorizontalAlignment = .leading
    button.contentEdgeInsets = .init(top: 0, left: 1, bottom: 0, right: 0)
    button.translatesAutoresizingMaskIntoConstraints = false
    return button
  }()

  /// 居中的几行：上方提示、候选文字（及旁边的提示）、下方提示
  private lazy var contentStack: UIStackView = {
    let stack = UIStackView(arrangedSubviews: [candidateLabel])
    stack.axis = .vertical
    stack.alignment = .center
    stack.spacing = 0
    stack.translatesAutoresizingMaskIntoConstraints = false
    return stack
  }()

  /// 上方与下方的提示，每行一个；行数随布局改变
  private var aboveLabels: [UILabel] = []
  private var belowLabels: [UILabel] = []

  private func showHints(_ rows: [NSAttributedString], in labels: inout [UILabel], above: Bool) {
    while labels.count > rows.count { labels.removeLast().removeFromSuperview() }
    while labels.count < rows.count {
      let label = Self.commentLabel()
      contentStack.insertArrangedSubview(label, at: above ? labels.count : contentStack.arrangedSubviews.count)
      labels.append(label)
    }
    zip(labels, rows).forEach {
      $0.attributedText = $1
      $0.accessibilityLabel = CandidateSuggestion.spoken($1)
    }
  }

  private static func commentLabel() -> UILabel {
    let label = UILabel(frame: .zero)
    label.textAlignment = .center
    label.lineBreakMode = .byTruncatingTail
    return label
  }

  private var candidateLabel: UILabel = {
    let label = UILabel(frame: .zero)
    label.textAlignment = .center
    label.translatesAutoresizingMaskIntoConstraints = false
    return label
  }()

  @available(*, unavailable)
  required init?(coder: NSCoder) {
    fatalError("init(coder:) has not been implemented")
  }

  /// 当每次 CandidateSuggestion 发生变化时调用此方法，来更新 UI
  func updateWithCandidateSuggestion(
    _ suggestion: CandidateSuggestion,
    style: CandidateBarStyle? = nil,
    showIndex: Bool? = nil,
    hints: CandidateHintLayout
  ) {
    self.style = style
    if let showIndex = showIndex {
      self.showIndex = showIndex
    }
    guard candidateSuggestion != suggestion || self.hints != hints else { return }
    self.hints = hints
    candidateSuggestion = suggestion

    // 调用此方法后，下面重载的属性 configurationState 就会包含新的 candidateSuggestion
    setNeedsUpdateConfiguration()
  }

  override func updateConfiguration(using state: UICellConfigurationState) {
    if let style = style, let attributeText = state.candidateSuggestion?.attributeString(showIndex: showIndex, hints: hints, style: style) {
      candidateLabel.attributedText = attributeText
      candidateLabel.accessibilityLabel = CandidateSuggestion.spoken(attributeText, ofWord: state.candidateSuggestion?.title)
      showHints(state.candidateSuggestion?.hintRows(at: \.above, of: hints, style: style, showIndex: showIndex) ?? [], in: &aboveLabels, above: true)
      showHints(state.candidateSuggestion?.hintRows(at: \.below, of: hints, style: style, showIndex: showIndex) ?? [], in: &belowLabels, above: false)
      let labels = aboveLabels + [candidateLabel] + belowLabels
      let columns = CandidateSuggestion.haveColumns(labels.compactMap(\.attributedText))
      contentStack.alignment = columns ? .leading : .center
      labels.forEach { $0.textAlignment = columns ? .left : .center }
      entryPlace.constant = state.candidateSuggestion?.endOfWord(hints: hints, style: style, showIndex: showIndex) ?? 0
    }
    let suggestion = state.candidateSuggestion
    entryButton.isHidden = suggestion?.textsWithEntry.isEmpty ?? true
    entryButton.accessibilityLabel = "词条 \(suggestion?.title ?? "")"
    entryButton.tintColor = (suggestion?.isAutocomplete ?? false) ? style?.preferredCandidateCommentTextColor : style?.candidateCommentTextColor

    var backgroundConfiguration = UIBackgroundConfiguration.clear()
    if (state.candidateSuggestion?.isAutocomplete ?? false) || state.isSelected || state.isHighlighted {
      backgroundConfiguration.cornerRadius = 5
      backgroundConfiguration.backgroundColor = style?.preferredCandidateBackgroundColor
    }

    self.backgroundConfiguration = backgroundConfiguration
  }

  /// 为 UICellConfigurationState 添加自定义属性 candidateSuggestion
  override var configurationState: UICellConfigurationState {
    var state = super.configurationState
    state.candidateSuggestion = candidateSuggestion
    return state
  }

  override func prepareForReuse() {
    super.prepareForReuse()

    candidateLabel.attributedText = nil
    (aboveLabels + belowLabels).forEach { $0.attributedText = nil }
    contentConfiguration = nil
    backgroundConfiguration = nil
  }
}

/// 扩展 UIConfigurationStateCustomKey，用来表示 state 中自定义的数据
private extension UIConfigurationStateCustomKey {
  static let candidateSuggestionItem = UIConfigurationStateCustomKey("com.ihsiao.apps.hamster.keyboard.CandidateSuggestionCell.item")
}

/// 扩展 UICellConfigurationState，添加自定义数据属性
private extension UICellConfigurationState {
  var candidateSuggestion: CandidateSuggestion? {
    get {
      self[.candidateSuggestionItem] as? CandidateSuggestion
    }
    set {
      self[.candidateSuggestionItem] = newValue
    }
  }
}

public extension CandidateSuggestion {
  /// comment 中每种提示的开头（U+2005），写作「标记 种类:内容」，见 rime/lua/vn_jyutping_combined.lua
  static let commentLineMark: Character = "\u{2005}"

  /// 释义一行最多占用的宽度：释义常比候选文字长得多，全部显示时一屏只剩两三个候选。一行有几种提示时，每种各有这么宽
  static let widthOfMeaning: CGFloat = 60

  /// 候选文字后面的 ⓘ 占用的宽度
  static let widthOfEntryIcon: CGFloat = 13

  /// emoji 的说明「〔牙〕」只显示「牙」：全角括号的宽度比字还大
  private static let aroundNote = CharacterSet(charactersIn: " 〔〕")

  /// cell 左右间距之和
  static let marginOfCell: CGFloat = 5

  /// 英语方案的释义分栏：每个中文释义一栏，它的各种读音在同一栏的上方与下方（english_readings.lua）。
  /// 种类 beside 是单词旁边的释义，其他种类的栏数与它相同，没有读音的栏为空
  static let columnMark: Character = "\u{2063}"
  private static let columnGap: CGFloat = 8
  private static let syllableGap: CGFloat = 3
  /// 逐字的读音：一个音节对应一个字，音节对准它的字。其他提示（释义、台语）对准整个词
  private static let syllabic: Set<String> = ["jyutping", "vietnamese"]

  private var fields: [Substring: Substring] {
    (subtitle ?? "").split(separator: Self.commentLineMark).reduce(into: [:]) { hints, field in
      if let colon = field.firstIndex(of: ":") { hints[field[..<colon]] = field[field.index(after: colon)...] }
    }
  }

  /// 一栏中的一项；`cells` 为逐字的内容，没有时整个居中
  private struct Entry {
    let text: String
    var cells: [String] = []
  }

  private struct Columns {
    /// 分栏的内容：释义，或候选文字本身
    let main: [Entry]
    let mainAttributes: [NSAttributedString.Key: Any]
    let widths: [CGFloat]
    /// 每一栏中各字的宽度，没有逐字读音的栏为空
    let cells: [[CGFloat]]
    /// 前面的单词或序号的宽度
    let lead: CGFloat
    /// 单词的音标与词性，写在单词下方的一行，使释义更靠左；为空时没有
    let note: String
    var width: CGFloat { widths.reduce(lead, +) }
  }

  private static func parts(_ text: Substring) -> [String] {
    text.split(separator: columnMark, omittingEmptySubsequences: false).map(String.init)
  }

  /// 一行中各栏的内容；同一行有几种提示时以「·」或空格连接
  private func entries(of row: CandidateHintLayout.Row, in fields: [Substring: Substring], for main: [String]) -> [Entry] {
    let found = row.compactMap { item -> (CandidateHintLayout.Item, String, [String])? in
      guard let hint = item.found(in: { fields[Substring($0)].map(String.init) }) else { return nil }
      var parts = Self.parts(Substring(hint.text))
      if let first = parts.firstIndex(where: { !$0.isEmpty }), let last = parts.lastIndex(where: { !$0.isEmpty }) {
        parts[first] = item.prefix + parts[first]
        parts[last] += item.suffix
      }
      return (item, hint.kind, parts)
    }
    return main.indices.map { column in
      let shown = found.filter { column < $0.2.count && !$0.2[column].isEmpty }
      let text = shown.reduce(into: "") { $0 += ($0.isEmpty ? "" : $1.0.separator) + $1.2[column] }
      guard shown.count == 1, !shown[0].0.tagged, Self.syllabic.contains(shown[0].1) else { return Entry(text: text) }
      let syllables = text.split(separator: " ").map(String.init)
      return Entry(text: text, cells: syllables.count == main[column].count ? syllables : [])
    }
  }

  /// 同样的读音与字每按一键要量许多次，所以记住
  private static let measured: NSCache<NSString, NSNumber> = {
    let cache = NSCache<NSString, NSNumber>()
    cache.countLimit = 4000
    return cache
  }()

  private static func width(_ text: String, _ attributes: [NSAttributedString.Key: Any]) -> CGFloat {
    let font = attributes[.font] as? UIFont
    let key = "\(font?.fontName ?? "") \(font?.pointSize ?? 0) \(text)" as NSString
    if let known = measured.object(forKey: key) { return CGFloat(known.doubleValue) }
    let width = NSAttributedString.withRareCharacters(text, attributes).size().width
    measured.setObject(NSNumber(value: Double(width)), forKey: key)
    return width
  }

  /// 释义分栏；没有释义而有逐字读音时，候选文字自己是一栏
  private func columns(of layout: CandidateHintLayout, style: CandidateBarStyle, showIndex: Bool) -> Columns? {
    let places = layout.places(at: index)
    let fields = self.fields
    let hint = hintAttributes(style)
    var main: [String], note = ""
    let mainAttributes: [NSAttributedString.Key: Any], lead: CGFloat
    if let beside = fields["beside"] {
      guard beside.contains(Self.columnMark) else { return nil }
      (main, mainAttributes) = (Self.parts(beside), hint)
      if !places.below.isEmpty, !title.allSatisfy(\.isWhitespace) {
        note = main[0].trimmingCharacters(in: .whitespaces)
        main[0] = ""
      }
      let word = wordString(showIndex: showIndex, style: style).size().width + (textsWithEntry.isEmpty ? 0 : Self.widthOfEntryIcon)
      lead = ceil(max(word, Self.width(note, hint))) + 4
    } else {
      // 旁边有提示或显示序号时，候选文字的位置由它们决定
      guard title.count > 1, places.beside.isEmpty, !showIndex || label.trimmingCharacters(in: .whitespaces).isEmpty else { return nil }
      (main, mainAttributes, lead) = ([title], wordAttributes(style), 0)
    }
    let rows = (places.above + places.below).map { entries(of: $0, in: fields, for: main) }
    guard fields["beside"] != nil || rows.contains(where: { !$0[0].cells.isEmpty }) else { return nil }
    var widths: [CGFloat] = [], cells: [[CGFloat]] = []
    for column in main.indices {
      let read = rows.map { $0[column] }
      let syllables = read.map(\.cells).filter { !$0.isEmpty }
      let own = syllables.isEmpty ? [] : main[column].enumerated().map { index, character in
        ceil(syllables.map { Self.width($0[index], hint) }.reduce(Self.width(String(character), mainAttributes), max)) + Self.syllableGap
      }
      let widest = read.filter { $0.cells.isEmpty }.map { Self.width($0.text, hint) }
        .reduce(own.isEmpty ? Self.width(main[column], mainAttributes) : own.reduce(0, +), max)
      let gap = fields["beside"] != nil && read.contains { !$0.text.isEmpty } ? Self.columnGap : 0
      widths.append(ceil(widest) + gap)
      cells.append(own)
    }
    let shown = zip(main, cells).map { Entry(text: $0, cells: $1.isEmpty ? [] : $0.map(String.init)) }
    return Columns(main: shown, mainAttributes: mainAttributes, widths: widths, cells: cells, lead: lead, note: note)
  }

  /// 每一项在它的栏中居中，逐字的内容在它的字的位置居中。空白是一个加宽的空格，所以与字体无关
  private func aligned(
    _ entries: [Entry], _ columns: Columns, after start: NSAttributedString = .init(), _ attributes: [NSAttributedString.Key: Any]
  ) -> NSAttributedString {
    let blank = Self.width("\u{A0}", attributes)
    let result = NSMutableAttributedString(attributedString: start)
    func pad(_ width: CGFloat) {
      guard width > 0.1 else { return }
      result.append(.init(string: "\u{A0}", attributes: attributes.merging([.kern: width - blank]) { $1 }))
    }
    func centre(_ text: String, in width: CGFloat) {
      let string = NSAttributedString.withRareCharacters(Self.keptInPlace(text), attributes)
      let rest = width - string.size().width
      pad(rest / 2)
      result.append(string)
      pad(rest / 2)
    }
    pad(columns.lead - start.size().width)
    for (index, entry) in entries.enumerated() {
      let width = columns.widths[index]
      guard !entry.cells.isEmpty else { centre(entry.text, in: width); continue }
      let rest = width - columns.cells[index].reduce(0, +)
      pad(rest / 2)
      zip(entry.cells, columns.cells[index]).forEach { centre($0, in: $1) }
      pad(rest / 2)
    }
    return result
  }

  /// 从左到右的标记，没有宽度
  private static let leftToRight = "\u{200E}"

  /// 阿拉伯字母、希伯来字母从右到左书写：它们在行首时整行从右排起，左右的空白对调，栏的次序也相反。
  /// 前后各加一个从左到右的标记，行的方向不变，词自己仍从右到左
  private static func keptInPlace(_ text: String) -> String {
    let isRightToLeft = text.unicodeScalars.contains { (0x590 ... 0x8FF).contains($0.value) || (0xFB1D ... 0xFEFC).contains($0.value) }
    return isRightToLeft ? leftToRight + text + leftToRight : text
  }

  /// 各行是否由 `aligned` 排成栏。这样的行从同一处开始，要左对齐：
  /// 居中时 UILabel 不计行尾加宽的空白，每行会偏移不同的距离
  static func haveColumns(_ rows: [NSAttributedString]) -> Bool {
    rows.contains { $0.string.contains("\u{A0}") }
  }

  /// 某个位置每一行显示的提示。没有注明种类的 comment 整个显示在一个位置的第一行
  func hints(at place: CandidateHintLayout.Place, of layout: CandidateHintLayout) -> [String] {
    let places = layout.places(at: index)
    let rows = places[keyPath: place]
    let comment = subtitle ?? ""
    guard comment.first == Self.commentLineMark else {
      let other = places.placeOfOther == place ? comment.trimmingCharacters(in: Self.aroundNote) : ""
      return rows.indices.map { $0 == 0 ? other : "" }
    }
    let hints = fields
    return layout.rows(at: place, for: index) { hints[Substring($0)].map(String.init) }
  }

  /// 候选文字上方或下方的各行，如「jan4 / 人 / nhân」。
  /// 没有内容的行为一个空格，使所有候选文字保持在同一高度
  func hintRows(at place: CandidateHintLayout.Place, of layout: CandidateHintLayout, style: CandidateBarStyle, showIndex: Bool = false) -> [NSAttributedString] {
    let rows = layout.places(at: index)[keyPath: place]
    if let columns = columns(of: layout, style: style, showIndex: showIndex) {
      let fields = self.fields
      let attributes = hintAttributes(style)
      return rows.enumerated().map { index, kinds in
        let note = place == \.below && index == 0 ? columns.note : ""
        return aligned(
          entries(of: kinds, in: fields, for: columns.main.map(\.text)), columns,
          after: .withRareCharacters(note, attributes), attributes
        )
      }
    }
    return hints(at: place, of: layout).map { NSAttributedString.withRareCharacters($0.isEmpty ? " " : $0, hintAttributes(style)) }
  }

  private func hintAttributes(_ style: CandidateBarStyle) -> [NSAttributedString.Key: Any] {
    [.foregroundColor: isAutocomplete ? style.preferredCandidateCommentTextColor : style.candidateCommentTextColor, .font: style.candidateCommentFont]
  }

  private func hintWidth(_ width: CGFloat, row: CandidateHintLayout.Row, whole: Bool) -> CGFloat {
    let isMeaning = row.contains { $0.kinds.contains { $0.hasPrefix(CandidateHintSettings.meaning) } }
    return isMeaning && !whole ? min(width, Self.widthOfMeaning * CGFloat(row.count)) : width
  }

  /// 各行中最宽者。`whole` 为展开的候选列表，释义完整显示
  func stackedWidth(title: CGFloat, hints: CandidateHintLayout, style: CandidateBarStyle, whole: Bool) -> CGFloat {
    if let columns = columns(of: hints, style: style, showIndex: false) {
      let width = max(title, ceil(columns.width))
      return textsWithEntry.isEmpty ? width : max(width, endOfWord(hints: hints, style: style, showIndex: false) + Self.widthOfEntryIcon)
    }
    let places: [CandidateHintLayout.Place] = [\.above, \.below]
    let visible = hints.places(at: index)
    let widest = places.flatMap { place in
      zip(visible[keyPath: place], hintRows(at: place, of: hints, style: style)).map { kinds, text in
        hintWidth(ceil(text.size().width), row: kinds, whole: whole)
      }
    }.reduce(title, max)
    // 候选文字居中，ⓘ 挂在它的右侧；提示比它们宽时不必加宽
    let isBeside = fields["beside"] != nil || self.hints(at: \.beside, of: hints).contains { !$0.isEmpty }
    return textsWithEntry.isEmpty || isBeside ? widest : max(widest, ceil((widest + title) / 2) + Self.widthOfEntryIcon)
  }

  /// 候选文字的末尾，从它那一行的开头算起：ⓘ 的位置
  func endOfWord(hints: CandidateHintLayout, style: CandidateBarStyle, showIndex: Bool) -> CGFloat {
    let word = ceil(wordString(showIndex: showIndex, style: style).size().width)
    guard let columns = columns(of: hints, style: style, showIndex: showIndex), columns.lead == 0,
          let last = columns.cells[0].last, let character = title.last
    else { return word }
    // 逐字排开时，最后一个字在它的位置居中
    let rest = columns.widths[0] - columns.cells[0].reduce(0, +)
    return ceil(columns.width - (rest + last - Self.width(String(character), columns.mainAttributes)) / 2)
  }

  private func wordAttributes(_ style: CandidateBarStyle) -> [NSAttributedString.Key: Any] {
    [.foregroundColor: isAutocomplete ? style.preferredCandidateTextColor : style.candidateTextColor, .font: style.candidateTextFont]
  }

  /// 朗读的内容：对齐用的空白不算
  static func spoken(_ text: NSAttributedString, ofWord word: String? = nil) -> String {
    // 逐字排开的「测 试」读作「测试」
    let joined = text.string.replacingOccurrences(of: leftToRight, with: "").replacingOccurrences(of: "(?<=\\p{Han})\u{A0}+(?=\\p{Han})", with: "", options: .regularExpression)
    let words = joined.split { $0 == " " || $0 == "\u{A0}" }.joined(separator: " ")
    // 逐字排开的候选文字仍是一个词
    guard let word, words.filter({ $0 != " " }) == word.filter({ $0 != " " }) else { return words }
    return word
  }

  /// 序号与候选文字
  private func wordString(showIndex: Bool, style: CandidateBarStyle) -> NSMutableAttributedString {
    let result = NSMutableAttributedString()

    let label = label.trimmingCharacters(in: .whitespaces)
    if showIndex, !label.isEmpty {
      let labelColor = isAutocomplete ? style.preferredCandidateLabelColor : style.candidateLabelColor
      let labelAttributeString = NSAttributedString(string: label, attributes: [.foregroundColor: labelColor, .font: style.candidateLabelFont])
      result.append(labelAttributeString)
    }

    let textAttributeString = NSAttributedString.withRareCharacters((showIndex && !label.isEmpty) ? " \(title)" : title, wordAttributes(style))
    result.append(textAttributeString)

    return result
  }

  func attributeString(showIndex: Bool, hints: CandidateHintLayout, style: CandidateBarStyle) -> NSAttributedString {
    let result = wordString(showIndex: showIndex, style: style)
    if let columns = columns(of: hints, style: style, showIndex: showIndex) {
      return aligned(columns.main, columns, after: columns.lead > 0 ? result : .init(), columns.mainAttributes)
    }

    let always = fields["beside"].map { [String($0)] } ?? []
    let beside = (always + self.hints(at: \.beside, of: hints)).filter { !$0.isEmpty }.joined(separator: " · ")
    if !beside.isEmpty {
      // 为 ⓘ 留出位置
      let attributes = hintAttributes(style), icon = textsWithEntry.isEmpty ? 0 : Self.widthOfEntryIcon
      result.append(.init(string: " ", attributes: attributes.merging([.kern: icon]) { $1 }))
      result.append(NSAttributedString.withRareCharacters(beside, attributes))
    }

    return result
  }
}

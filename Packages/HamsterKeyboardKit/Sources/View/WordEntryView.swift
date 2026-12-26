//
//  WordEntryView.swift
//
//  候选文字的词条面板：各语言的全部读音与释义、逐字与相关词。点相关词打开它的词条。
//  标题旁的「版式」换一种样子：原样是这里画的文字，其他是网页（rime/dict_display），网页出错时回到原样；
//  「繁／简」切换汉字，英语候选的词义随之改变；日语词条保持原字
//

import HamsterKit
import RimeKit
import UIKit

class WordEntryView: KeyboardPanelView, UITextViewDelegate {
  private static let scheme = "word:"
  private static let designKey = "dictionary.design"
  private let open: (String) -> Void
  private let confirm: () -> Void
  private let texts: [String]
  private let plain = UITextView(frame: .zero)
  private let dictionary = DictEntries.onPhone
  private let display = DictDisplay(folder: DictEntries.folder)
  private var web: DictWebView?

  private var design: String {
    get { UserDefaults.hamster.string(forKey: Self.designKey) ?? DictDisplay.plain }
    set { UserDefaults.hamster.set(newValue, forKey: Self.designKey) }
  }

  /// `texts`: 要查的文字；没有词条的整句按词拆开
  init(texts: [String], textColor: UIColor, background: UIColor?, back: (() -> Void)?, open: @escaping (String) -> Void, confirm: @escaping () -> Void, changed: @escaping () -> Void, close: @escaping () -> Void) {
    self.open = open
    self.confirm = confirm
    self.texts = texts
    let content = UIView(frame: .zero)
    let script = Self.tool(textColor, "WordEntryScript"), look = Self.tool(textColor, "WordEntryDesign")
    let tools = UIStackView(arrangedSubviews: [look, script])
    super.init(title: "词条 " + texts.joined(separator: " "), content: content, textColor: textColor, background: background, tool: tools, back: back, close: close)
    plain.isEditable = false
    plain.backgroundColor = .clear
    plain.textContainerInset = .init(top: 0, left: 0, bottom: 12, right: 0)
    plain.linkTextAttributes = [.foregroundColor: textColor, .underlineStyle: NSUnderlineStyle.single.rawValue]
    fill(content, with: plain)
    look.setTitle("版式", for: .normal)
    look.isHidden = display == nil
    func title() {
      // 点了会变成的
      let next = Rime.showsTraditionalMeanings ? "简体" : "繁體"
      script.setTitle(next, for: .normal)
      script.accessibilityLabel = "显示" + next
    }
    title()
    show()
    script.addAction(UIAction { [weak self] _ in
      Rime.shared.showMeanings(traditional: !Rime.showsTraditionalMeanings)
      title()
      self?.show()
      changed()
    }, for: .touchUpInside)
    look.addAction(UIAction { [weak self] _ in self?.show(picking: true) }, for: .touchUpInside)
    let tap = UITapGestureRecognizer(target: self, action: #selector(tapPlain(_:)))
    tap.cancelsTouchesInView = false
    plain.addGestureRecognizer(tap)
    plain.delegate = self
    plain.accessibilityIdentifier = "WordEntry"
  }

  private static func tool(_ color: UIColor, _ identifier: String) -> UIButton {
    let button = UIButton(type: .system)
    button.setTitleColor(color, for: .normal)
    button.titleLabel?.font = .systemFont(ofSize: 15, weight: .medium)
    button.contentEdgeInsets = .init(top: 0, left: 10, bottom: 0, right: 10)
    button.accessibilityIdentifier = identifier
    return button
  }

  private func fill(_ view: UIView, with inner: UIView) {
    inner.translatesAutoresizingMaskIntoConstraints = false
    view.addSubview(inner)
    NSLayoutConstraint.activate([
      inner.topAnchor.constraint(equalTo: view.topAnchor),
      inner.bottomAnchor.constraint(equalTo: view.bottomAnchor),
      inner.leadingAnchor.constraint(equalTo: view.leadingAnchor),
      inner.trailingAnchor.constraint(equalTo: view.trailingAnchor),
    ])
  }

  private func show(picking: Bool = false) {
    let page = DictPage(dictionary?.entries(for: texts) ?? [], in: dictionary, simplified: !Rime.showsTraditionalMeanings, titles: false)
    plain.attributedText = text(of: page)
    guard picking || design != DictDisplay.plain, let display, let content = plain.superview else { return showPlain() }
    if web == nil {
      let made = DictWebView(
        display: display, font: Bundle.hamsterKeyboard.url(forResource: "NomNaTong-Rare", withExtension: "otf"),
        said: { [weak self] in self?.hear($0) }, failed: { [weak self] in self?.showPlain() })
      made.isOpaque = false
      made.backgroundColor = .clear
      made.scrollView.backgroundColor = .clear
      made.accessibilityIdentifier = "WordEntryPage"
      fill(content, with: made)
      web = made
    }
    plain.isHidden = true
    web?.isHidden = false
    web?.show(page, design: design, picking: picking, ownBar: false)
  }

  private func showPlain() {
    plain.isHidden = false
    web?.isHidden = true
  }

  private func hear(_ message: DictDisplay.Message) {
    switch message {
    case let .open(word): open(word)
    case .confirm: confirm()
    case let .design(name):
      design = name
      show()
    }
  }

  @objc private func tapPlain(_ gesture: UITapGestureRecognizer) {
    var point = gesture.location(in: plain)
    point.x -= plain.textContainerInset.left
    point.y -= plain.textContainerInset.top
    let manager = plain.layoutManager
    let glyph = manager.glyphIndex(for: point, in: plain.textContainer)
    if glyph < manager.numberOfGlyphs {
      let character = manager.characterIndexForGlyph(at: glyph)
      if character < plain.attributedText.length,
         plain.attributedText.attribute(.link, at: character, effectiveRange: nil) != nil,
         manager.boundingRect(forGlyphRange: NSRange(location: glyph, length: 1), in: plain.textContainer).contains(point) { return }
    }
    confirm()
  }

  func textView(_ textView: UITextView, shouldInteractWith url: URL, in range: NSRange, interaction: UITextItemInteraction) -> Bool {
    if interaction == .invokeDefaultAction, let word = url.absoluteString.dropFirst(Self.scheme.count).removingPercentEncoding { open(word) }
    return false
  }

  private func text(of page: DictPage) -> NSAttributedString {
    let result = NSMutableAttributedString()
    let indent = NSMutableParagraphStyle()
    indent.headIndent = 12
    indent.firstLineHeadIndent = 12
    indent.paragraphSpacing = 2
    for piece in page.pieces {
      let (size, alpha): (CGFloat, CGFloat) = switch piece.kind {
        case .word: (24, 1)
        case .heading: (12, 0.6)
        case .line: (15, 1)
        case .link: (16, 1)
        case .summary: (13, 0.8)
        case .missing: (14, 0.7)
      }
      var attributes: [NSAttributedString.Key: Any] = [
        .font: UIFont.systemFont(ofSize: size, weight: piece.kind == .heading ? .medium : .regular),
        .foregroundColor: textColor.withAlphaComponent(alpha),
      ]
      if [.line, .link, .summary].contains(piece.kind) { attributes[.paragraphStyle] = indent }
      if let word = piece.word {
        attributes[.link] = word.addingPercentEncoding(withAllowedCharacters: .alphanumerics.intersection(.init(charactersIn: "a" ... "z"))).flatMap { URL(string: Self.scheme + $0) }
      }
      result.append(NSAttributedString.withRareCharacters(piece.text, attributes))
    }
    return result
  }
}

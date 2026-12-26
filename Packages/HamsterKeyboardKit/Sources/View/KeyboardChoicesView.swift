//
//  KeyboardChoicesView.swift
//
//  按键区域上的选择列表：输入方案、候选栏布局。工具栏图标与快捷指令都打开它
//

import HamsterUIKit
import UIKit

/// 可在键盘上选择的内容。再次触发同一项为关闭
enum KeyboardChoices: String {
  case schema
  case layout

  static let didToggle = Notification.Name("KeyboardChoices.didToggle")

  func toggle() {
    NotificationCenter.default.post(name: Self.didToggle, object: rawValue)
  }
}

class KeyboardChoicesView: KeyboardPanelView {
  /// 样例的一行：显示的内容，及说明它是什么
  struct SampleRow {
    let text: NSAttributedString
    let label: String
  }

  struct Choice {
    let title: String
    var sample: [SampleRow] = []
    let isCurrent: Bool
    let choose: () -> Void
  }

  private static let columns = 2

  let kind: KeyboardChoices

  init(kind: KeyboardChoices, title: String, choices: [Choice], textColor: UIColor, background: UIColor?, close: @escaping () -> Void) {
    self.kind = kind
    let grid = UIStackView(frame: .zero)
    grid.axis = .vertical
    grid.spacing = 6
    grid.translatesAutoresizingMaskIntoConstraints = false

    let scroll = UIScrollView(frame: .zero)
    scroll.addSubview(grid)
    if #available(iOS 26.0, *) {
      [scroll.topEdgeEffect, scroll.bottomEdgeEffect].forEach { $0.isHidden = true }
    }
    super.init(title: title, content: scroll, textColor: textColor, background: background, close: close)

    for start in stride(from: 0, to: choices.count, by: Self.columns) {
      let row = UIStackView(arrangedSubviews: (start ..< start + Self.columns).map { index in
        index < choices.count ? button(for: choices[index], textColor: textColor) : UIView()
      })
      row.distribution = .fillEqually
      row.spacing = 6
      grid.addArrangedSubview(row)
    }
    NSLayoutConstraint.activate([
      grid.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor),
      grid.leadingAnchor.constraint(equalTo: scroll.contentLayoutGuide.leadingAnchor),
      grid.trailingAnchor.constraint(equalTo: scroll.contentLayoutGuide.trailingAnchor),
      grid.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor, constant: -6),
      grid.widthAnchor.constraint(equalTo: scroll.frameLayoutGuide.widthAnchor),
    ])
  }

  private func button(for choice: Choice, textColor: UIColor) -> UIButton {
    let button = UIButton(type: .system, primaryAction: UIAction(title: choice.title) { [weak self] _ in
      choice.choose()
      self?.close()
    })
    button.titleLabel?.font = .systemFont(ofSize: 15, weight: choice.isCurrent ? .semibold : .regular)
    button.titleLabel?.adjustsFontSizeToFitWidth = true
    button.titleLabel?.minimumScaleFactor = 0.6
    button.contentEdgeInsets = .init(top: 0, left: 8, bottom: 0, right: 8)
    button.tintColor = textColor
    button.layer.cornerRadius = 8
    button.backgroundColor = textColor.withAlphaComponent(choice.isCurrent ? 0.24 : 0.07)
    button.accessibilityTraits = choice.isCurrent ? [.button, .selected] : .button
    if choice.isCurrent {
      button.setImage(UIImage(systemName: "checkmark", withConfiguration: UIImage.SymbolConfiguration(pointSize: 12, weight: .semibold)), for: .normal)
      button.imageEdgeInsets = .init(top: 0, left: 0, bottom: 0, right: 6)
    }
    if choice.sample.isEmpty {
      button.heightAnchor.constraint(equalToConstant: 42).isActive = true
    } else {
      show(choice.sample, in: button, textColor: textColor)
    }
    return button
  }

  /// 标题在上，下面每行左侧为样例（与候选栏相同的样式），右侧说明这一行是什么
  private func show(_ sample: [SampleRow], in button: UIButton, textColor: UIColor) {
    button.contentVerticalAlignment = .top
    button.contentHorizontalAlignment = .leading
    button.contentEdgeInsets = .init(top: 5, left: 10, bottom: 0, right: 8)
    button.accessibilityLabel = ([button.currentTitle ?? ""] + sample.map(\.label)).joined(separator: "，")

    let width = sample.map { ceil($0.text.size().width) }.max() ?? 0
    let alignment: NSTextAlignment = CandidateSuggestion.haveColumns(sample.map(\.text)) ? .left : .center
    let texts = sample.map { row -> UILabel in
      let label = UILabel(frame: .zero)
      label.attributedText = row.text
      label.textAlignment = alignment
      return label
    }
    let rows = zip(texts, sample).map { text, row -> UIView in
      let label = UILabel(frame: .zero)
      label.text = row.label
      label.font = .systemFont(ofSize: 11)
      label.textColor = textColor.withAlphaComponent(0.7)
      label.adjustsFontSizeToFitWidth = true
      label.minimumScaleFactor = 0.7
      let line = UIStackView(arrangedSubviews: [text, label])
      line.spacing = 10
      line.alignment = .center
      return line
    }
    let stack = UIStackView(arrangedSubviews: rows)
    stack.axis = .vertical
    stack.isUserInteractionEnabled = false
    stack.translatesAutoresizingMaskIntoConstraints = false
    button.addSubview(stack)
    NSLayoutConstraint.activate([
      stack.topAnchor.constraint(equalTo: button.topAnchor, constant: 27),
      stack.leadingAnchor.constraint(equalTo: button.leadingAnchor, constant: 10),
      stack.trailingAnchor.constraint(equalTo: button.trailingAnchor, constant: -8),
      stack.bottomAnchor.constraint(lessThanOrEqualTo: button.bottomAnchor, constant: -8),
    ] + texts.map { $0.widthAnchor.constraint(equalToConstant: width) })
  }
}

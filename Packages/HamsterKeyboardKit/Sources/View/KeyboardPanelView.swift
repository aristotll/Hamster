//
//  KeyboardPanelView.swift
//
//  盖在按键区域上的面板：标题、关闭按钮（可带返回按钮），下面是内容。选择列表与词条共用
//

import HamsterUIKit
import UIKit

class KeyboardPanelView: NibLessView {
  let close: () -> Void
  let textColor: UIColor

  init(title: String, content: UIView, textColor: UIColor, background: UIColor?, tool: UIView? = nil, back: (() -> Void)? = nil, close: @escaping () -> Void) {
    self.close = close
    self.textColor = textColor
    super.init(frame: .zero)
    backgroundColor = background

    let heading = UILabel(frame: .zero)
    heading.attributedText = .withRareCharacters(title, [.font: UIFont.systemFont(ofSize: 14, weight: .medium), .foregroundColor: textColor])

    let closeButton = Self.button("xmark", "关闭", textColor, close)
    let backButton = Self.button("chevron.backward", "返回", textColor) { back?() }
    backButton.isHidden = back == nil

    [backButton, heading, closeButton, content].forEach {
      $0.translatesAutoresizingMaskIntoConstraints = false
      addSubview($0)
    }
    if let tool {
      tool.translatesAutoresizingMaskIntoConstraints = false
      addSubview(tool)
      NSLayoutConstraint.activate([
        tool.trailingAnchor.constraint(equalTo: closeButton.leadingAnchor),
        tool.centerYAnchor.constraint(equalTo: closeButton.centerYAnchor),
        tool.heightAnchor.constraint(equalToConstant: 36),
        heading.trailingAnchor.constraint(lessThanOrEqualTo: tool.leadingAnchor),
      ])
    }
    NSLayoutConstraint.activate([
      backButton.leadingAnchor.constraint(equalTo: leadingAnchor),
      backButton.centerYAnchor.constraint(equalTo: closeButton.centerYAnchor),
      heading.leadingAnchor.constraint(equalTo: leadingAnchor, constant: back == nil ? 12 : 46),
      heading.trailingAnchor.constraint(lessThanOrEqualTo: closeButton.leadingAnchor),
      heading.centerYAnchor.constraint(equalTo: closeButton.centerYAnchor),
      closeButton.topAnchor.constraint(equalTo: topAnchor),
      closeButton.trailingAnchor.constraint(equalTo: trailingAnchor),
      content.topAnchor.constraint(equalTo: closeButton.bottomAnchor),
      content.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 8),
      content.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -8),
      content.bottomAnchor.constraint(equalTo: bottomAnchor),
    ])
  }

  private static func button(_ image: String, _ label: String, _ color: UIColor, _ action: @escaping () -> Void) -> UIButton {
    let button = UIButton(type: .system, primaryAction: UIAction(image: UIImage(systemName: image)) { _ in action() })
    button.tintColor = color
    button.accessibilityLabel = label
    button.widthAnchor.constraint(equalToConstant: 48).isActive = true
    button.heightAnchor.constraint(equalToConstant: 36).isActive = true
    return button
  }
}

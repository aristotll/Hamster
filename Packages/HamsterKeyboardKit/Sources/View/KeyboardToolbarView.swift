//
//  KeyboardToolbarView.swift
//
//
//  Created by morse on 2023/8/19.
//

import Combine
import HamsterKit
import HamsterUIKit
import UIKit

/**
 键盘工具栏

 用于显示：
 1. 候选文字，包含横向部分文字显示及下拉显示全部文字
 2. 常用功能视图
 */
class KeyboardToolbarView: NibLessView {
  private let appearance: KeyboardAppearance
  private let actionHandler: KeyboardActionHandler
  private let keyboardContext: KeyboardContext
  private var rimeContext: RimeContext
  private var style: CandidateBarStyle
  private var userInterfaceStyle: UIUserInterfaceStyle
  private var oldBounds: CGRect = .zero
  private var subscriptions = Set<AnyCancellable>()

  /// 常用功能项: 仓输入法App
  lazy var iconButton: UIButton = {
    let button = UIButton(type: .custom)
    button.translatesAutoresizingMaskIntoConstraints = false
    button.setImage(UIImage(systemName: "r.circle"), for: .normal)
    button.setPreferredSymbolConfiguration(.init(font: .systemFont(ofSize: 18), scale: .default), forImageIn: .normal)
    button.tintColor = style.toolbarButtonFrontColor
    button.backgroundColor = style.toolbarButtonBackgroundColor
    button.addTarget(self, action: #selector(openHamsterAppTouchDownAction), for: .touchDown)
    button.addTarget(self, action: #selector(openHamsterAppTouchUpAction), for: .touchUpInside)
    button.addTarget(self, action: #selector(touchCancel), for: .touchCancel)
    button.addTarget(self, action: #selector(touchCancel), for: .touchUpOutside)

    return button
  }()

  /// 解散键盘 Button
  lazy var dismissKeyboardButton: UIButton = {
    let button = UIButton(type: .custom)
    button.translatesAutoresizingMaskIntoConstraints = false
    button.setImage(UIImage(systemName: "chevron.down.circle"), for: .normal)
    button.setPreferredSymbolConfiguration(.init(font: .systemFont(ofSize: 18), scale: .default), forImageIn: .normal)
    button.tintColor = style.toolbarButtonFrontColor
    button.backgroundColor = style.toolbarButtonBackgroundColor
    button.addTarget(self, action: #selector(dismissKeyboardTouchDownAction), for: .touchDown)
    button.addTarget(self, action: #selector(dismissKeyboardTouchUpAction), for: .touchUpInside)
    button.addTarget(self, action: #selector(touchCancel), for: .touchCancel)
    button.addTarget(self, action: #selector(touchCancel), for: .touchUpOutside)
    return button
  }()

  /// 打开输入方案列表
  lazy var schemaButton = choicesButton(.schema, image: "character.bubble", label: "输入方案")

  /// 打开候选栏布局列表
  lazy var layoutListButton = choicesButton(.layout, image: "list.bullet.rectangle", label: "候选栏布局")

  private func choicesButton(_ kind: KeyboardChoices, image: String, label: String) -> UIButton {
    let button = UIButton(type: .system, primaryAction: UIAction(image: UIImage(systemName: image)) { _ in kind.toggle() })
    button.translatesAutoresizingMaskIntoConstraints = false
    button.setPreferredSymbolConfiguration(.init(font: .systemFont(ofSize: 18), scale: .default), forImageIn: .normal)
    button.tintColor = style.toolbarButtonFrontColor
    button.accessibilityLabel = label
    return button
  }

  /// 图标依次排列：仓、输入方案、候选栏布局
  private lazy var choicesStack: UIStackView = {
    let stack = UIStackView(arrangedSubviews: showsHintLayoutButton ? [schemaButton, layoutListButton] : [schemaButton])
    stack.translatesAutoresizingMaskIntoConstraints = false
    return stack
  }()

  /// 切换候选栏布局 Button，显示当前布局的名称
  lazy var hintLayoutButton: UIButton = {
    let button = UIButton(type: .system)
    button.translatesAutoresizingMaskIntoConstraints = false
    button.titleLabel?.font = .systemFont(ofSize: 13)
    button.titleLabel?.adjustsFontSizeToFitWidth = true
    button.titleLabel?.minimumScaleFactor = 0.7
    button.tintColor = style.toolbarButtonFrontColor
    button.accessibilityHint = "切换候选栏布局"
    button.addTarget(self, action: #selector(nextHintLayout), for: .touchUpInside)
    return button
  }()

  /// 推测的下一词，代替布局的名称
  private lazy var nextWordsStack: UIStackView = {
    let stack = UIStackView()
    stack.translatesAutoresizingMaskIntoConstraints = false
    stack.distribution = .fillEqually
    stack.isHidden = true
    return stack
  }()

  private func show(nextWords: [String]) {
    nextWordsStack.arrangedSubviews.forEach { $0.removeFromSuperview() }
    for word in nextWords {
      let button = UIButton(type: .system, primaryAction: UIAction(title: word) { [weak self] _ in self?.rimeContext.insertNextWord?(word) })
      button.titleLabel?.font = .systemFont(ofSize: 18)
      button.titleLabel?.adjustsFontSizeToFitWidth = true
      button.titleLabel?.minimumScaleFactor = 0.7
      button.tintColor = style.candidateTextColor
      button.accessibilityLabel = "下一词 " + word
      nextWordsStack.addArrangedSubview(button)
    }
    nextWordsStack.isHidden = nextWords.isEmpty
    hintLayoutButton.isHidden = !nextWords.isEmpty
  }

  // TODO: 常用功能栏
  lazy var commonFunctionBar: UIView = {
    let view = UIView(frame: .zero)
    view.translatesAutoresizingMaskIntoConstraints = false
    return view
  }()

  /// 候选文字视图
  lazy var candidateBarView: CandidateBarView = makeCandidateBarView()

  private func makeCandidateBarView() -> CandidateBarView {
    CandidateBarView(
      style: style,
      actionHandler: actionHandler,
      keyboardContext: keyboardContext,
      rimeContext: rimeContext
    )
  }

  init(appearance: KeyboardAppearance, actionHandler: KeyboardActionHandler, keyboardContext: KeyboardContext, rimeContext: RimeContext) {
    self.appearance = appearance
    self.actionHandler = actionHandler
    self.keyboardContext = keyboardContext
    self.rimeContext = rimeContext
    // KeyboardToolbarView 为 candidateBarStyle 样式根节点, 这里生成一次，减少计算次数
    self.style = appearance.candidateBarStyle
    self.userInterfaceStyle = keyboardContext.colorScheme

    super.init(frame: .zero)

    setupSubview()

    combine()
  }

  func setupSubview() {
    constructViewHierarchy()
    activateViewConstraints()
    setupAppearance()
  }

  override func layoutSubviews() {
    super.layoutSubviews()

    if userInterfaceStyle != keyboardContext.colorScheme {
      userInterfaceStyle = keyboardContext.colorScheme
      setupAppearance()
      candidateBarView.setStyle(self.style)
    }
  }

  override func constructViewHierarchy() {
    addSubview(commonFunctionBar)
    if keyboardContext.displayAppIconButton {
      commonFunctionBar.addSubview(iconButton)
    }
    if keyboardContext.displayKeyboardDismissButton {
      commonFunctionBar.addSubview(dismissKeyboardButton)
    }
    commonFunctionBar.addSubview(choicesStack)
    commonFunctionBar.addSubview(nextWordsStack)
    if showsHintLayoutButton {
      commonFunctionBar.addSubview(hintLayoutButton)
      updateHintLayoutButton()
    }
  }

  override func activateViewConstraints() {
    var constraints: [NSLayoutConstraint] = [
      commonFunctionBar.topAnchor.constraint(equalTo: topAnchor),
      commonFunctionBar.bottomAnchor.constraint(equalTo: bottomAnchor),
      commonFunctionBar.leadingAnchor.constraint(equalTo: leadingAnchor),
      commonFunctionBar.trailingAnchor.constraint(equalTo: trailingAnchor),
      choicesStack.leadingAnchor.constraint(
        equalTo: keyboardContext.displayAppIconButton ? iconButton.trailingAnchor : commonFunctionBar.leadingAnchor),
      choicesStack.centerYAnchor.constraint(equalTo: commonFunctionBar.centerYAnchor),
      nextWordsStack.leadingAnchor.constraint(equalTo: choicesStack.trailingAnchor),
      nextWordsStack.trailingAnchor.constraint(
        equalTo: keyboardContext.displayKeyboardDismissButton ? dismissKeyboardButton.leadingAnchor : commonFunctionBar.trailingAnchor),
      nextWordsStack.topAnchor.constraint(equalTo: commonFunctionBar.topAnchor),
      nextWordsStack.bottomAnchor.constraint(equalTo: commonFunctionBar.bottomAnchor),
    ] + choicesStack.arrangedSubviews.flatMap {
      [$0.widthAnchor.constraint(equalToConstant: 44), $0.heightAnchor.constraint(equalToConstant: 44)]
    }

    if keyboardContext.displayAppIconButton {
      constraints.append(contentsOf: [
        iconButton.leadingAnchor.constraint(equalTo: commonFunctionBar.leadingAnchor),
        iconButton.heightAnchor.constraint(equalTo: iconButton.widthAnchor),
        iconButton.topAnchor.constraint(lessThanOrEqualTo: commonFunctionBar.topAnchor),
        commonFunctionBar.bottomAnchor.constraint(greaterThanOrEqualTo: iconButton.bottomAnchor),
        iconButton.centerYAnchor.constraint(equalTo: commonFunctionBar.centerYAnchor),
      ])
    }

    if keyboardContext.displayKeyboardDismissButton {
      constraints.append(contentsOf: [
        dismissKeyboardButton.heightAnchor.constraint(equalTo: dismissKeyboardButton.widthAnchor),
        dismissKeyboardButton.trailingAnchor.constraint(equalTo: commonFunctionBar.trailingAnchor),
        dismissKeyboardButton.topAnchor.constraint(lessThanOrEqualTo: commonFunctionBar.topAnchor),
        commonFunctionBar.bottomAnchor.constraint(greaterThanOrEqualTo: dismissKeyboardButton.bottomAnchor),
        dismissKeyboardButton.centerYAnchor.constraint(equalTo: commonFunctionBar.centerYAnchor),
      ])
    }

    if showsHintLayoutButton {
      let centered = hintLayoutButton.centerXAnchor.constraint(equalTo: commonFunctionBar.centerXAnchor)
      centered.priority = .defaultLow
      constraints.append(contentsOf: [
        hintLayoutButton.trailingAnchor.constraint(
          lessThanOrEqualTo: keyboardContext.displayKeyboardDismissButton ? dismissKeyboardButton.leadingAnchor : commonFunctionBar.trailingAnchor,
          constant: -8),
        centered,
        hintLayoutButton.centerYAnchor.constraint(equalTo: commonFunctionBar.centerYAnchor),
        hintLayoutButton.heightAnchor.constraint(greaterThanOrEqualToConstant: 40),
        hintLayoutButton.leadingAnchor.constraint(greaterThanOrEqualTo: choicesStack.trailingAnchor),
      ])
    }

    NSLayoutConstraint.activate(constraints)
  }

  override func setupAppearance() {
    self.style = appearance.candidateBarStyle
    if keyboardContext.displayAppIconButton {
      iconButton.tintColor = style.toolbarButtonFrontColor
    }
    if keyboardContext.displayKeyboardDismissButton {
      dismissKeyboardButton.tintColor = style.toolbarButtonFrontColor
    }
    [hintLayoutButton, schemaButton, layoutListButton].forEach { $0.tintColor = style.toolbarButtonFrontColor }
  }

  /// 不显示 comment 时，布局没有作用
  private var showsHintLayoutButton: Bool {
    keyboardContext.hamsterConfiguration?.toolbar?.displayCommentOfCandidateWord ?? false
  }

  private func updateHintLayoutButton() {
    // 没有完全访问权限时键盘不能写入任何文件，输入过的词一个也记不住
    let title = keyboardContext.hasFullAccess ? keyboardContext.hintSettings.title(of: keyboardContext.hintSettings.layout) : "记不住新词：请在设置中允许完全访问"
    if hintLayoutButton.title(for: .normal) != title { hintLayoutButton.setTitle(title, for: .normal) }
  }

  @objc func nextHintLayout() {
    keyboardContext.hintSettings.chooseNext()
  }

  /// 候选栏的高度与单元格都由布局决定，因此重新创建，下次输入时显示
  private func hintLayoutChanged() {
    updateHintLayoutButton()
    candidateBarView.removeFromSuperview()
    candidateBarView = makeCandidateBarView()
  }

  func combine() {
    NotificationCenter.default.publisher(for: CandidateHintSettings.didChange)
      .receive(on: DispatchQueue.main)
      .sink { [weak self] _ in self?.hintLayoutChanged() }
      .store(in: &subscriptions)

    rimeContext.$nextWords
      .receive(on: DispatchQueue.main)
      .sink { [weak self] in self?.show(nextWords: $0) }
      .store(in: &subscriptions)

    rimeContext.userInputKeyPublished
      .receive(on: DispatchQueue.main)
      .sink { [weak self] in
        guard let self = self else { return }
        let isEmpty = $0.isEmpty
        if isEmpty, self.showsHintLayoutButton { self.updateHintLayoutButton() }
        self.commonFunctionBar.isHidden = !isEmpty
        self.candidateBarView.isHidden = isEmpty

        if self.candidateBarView.superview == nil {
          candidateBarView.setStyle(self.style)
          addSubview(candidateBarView)
          candidateBarView.fillSuperview()
        }

        // 检测是否启用内嵌编码
        guard !keyboardContext.enableEmbeddedInputMode else { return }
        if self.keyboardContext.keyboardType.isChineseNineGrid {
          // Debug
          // self.phoneticArea.text = inputKeys + " | " + self.rimeContext.t9UserInputKey
          candidateBarView.phoneticLabel.text = self.rimeContext.t9UserInputKey
        } else {
          candidateBarView.phoneticLabel.text = $0
        }
      }
      .store(in: &subscriptions)
  }

  @objc func dismissKeyboardTouchDownAction() {
    dismissKeyboardButton.backgroundColor = style.toolbarButtonPressedBackgroundColor
  }

  @objc func dismissKeyboardTouchUpAction() {
    dismissKeyboardButton.backgroundColor = style.toolbarButtonBackgroundColor
    actionHandler.handle(.release, on: .dismissKeyboard)
  }

  @objc func openHamsterAppTouchDownAction() {
    iconButton.backgroundColor = style.toolbarButtonPressedBackgroundColor
  }

  @objc func openHamsterAppTouchUpAction() {
    iconButton.backgroundColor = style.toolbarButtonPressedBackgroundColor
    actionHandler.handle(.release, on: .url(URL(string: "hamster2line://app/main"), id: "openHamster"))
  }

  @objc func touchCancel() {
    dismissKeyboardButton.backgroundColor = style.toolbarButtonBackgroundColor
    iconButton.backgroundColor = style.toolbarButtonBackgroundColor
  }
}

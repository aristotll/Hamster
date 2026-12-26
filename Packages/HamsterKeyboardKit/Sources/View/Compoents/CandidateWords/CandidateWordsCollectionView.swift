//
//  CandidateWordsCollectionView.swift
//
//
//  Created by morse on 2023/8/19.
//

import Combine
import HamsterKit
import OSLog
import UIKit

/**
 候选文字集合视图
 */
public class CandidateWordsCollectionView: UICollectionView {
  var style: CandidateBarStyle

  /// RIME 上下文
  let rimeContext: RimeContext

  let keyboardContext: KeyboardContext

  let actionHandler: KeyboardActionHandler

  /// 水平滚动方向布局
  let horizontalLayout: UICollectionViewLayout

  /// 垂直滚动方向布局
  let verticalLayout: UICollectionViewLayout

  /// Combine
  var subscriptions = Set<AnyCancellable>()

  /// 候选栏状态
  var candidatesViewState: CandidateBarView.State

  /// 当前用户输入，用来判断滚动候选栏是否滚动到首个首选字
  var currentUserInputKey: String = ""

  /// 显示的候选。次序与 RIME 的不同，选择时使用候选自己的 `index`，见 `inOrderOfDisplay`
  private(set) var shown: [CandidateSuggestion] = []

  /// 排版的候选个数。每个候选都要量出宽度，而一次能看到的只有几个：先排这么多，滚动到最后一个时再加
  private static let batch = 24
  private var limit = CandidateWordsCollectionView.batch
  private var laidOut: ArraySlice<CandidateSuggestion> { shown.prefix(limit) }

  /// 布局与高度在两次刷新之间不变；逐个候选重新读取会使每次按键变慢
  private lazy var hints = keyboardContext.hintLayout
  private lazy var heightOfWords = heightOfToolbarForWords
  private var widths: [Int: CGFloat] = [:]

  private var heightOfToolbarForWords: CGFloat {
    keyboardContext.heightOfToolbar - (keyboardContext.enableEmbeddedInputMode ? 0 : keyboardContext.heightOfCodingArea) - 6
  }

  /// 展开的列表中每个候选的提示布局，见 `hintLayout(at:)`
  private var rowLayouts: (key: RowKey, layouts: [CandidateHintLayout])?

  init(
    style: CandidateBarStyle,
    keyboardContext: KeyboardContext,
    actionHandler: KeyboardActionHandler,
    rimeContext: RimeContext
  ) {
    self.style = style
    self.keyboardContext = keyboardContext
    self.actionHandler = actionHandler
    self.rimeContext = rimeContext
    self.candidatesViewState = keyboardContext.candidatesViewState

    self.horizontalLayout = {
      let layout = AlignedCollectionViewFlowLayout(horizontalAlignment: .justified, verticalAlignment: .center)
      layout.scrollDirection = .horizontal
      return layout
    }()

    self.verticalLayout = {
      let layout = SeparatorCollectionViewFlowLayout()
      layout.scrollDirection = .vertical
      return layout
    }()

    super.init(frame: .zero, collectionViewLayout: horizontalLayout)

    self.delegate = self
    self.dataSource = self
    self.register(CandidateWordCell.self, forCellWithReuseIdentifier: CandidateWordCell.identifier)

    self.backgroundColor = UIColor.clear
    // 使用 iOS 26 及以上 SDK 编译时，系统会模糊滚动视图的边缘，候选栏因此变得模糊
    if #available(iOS 26.0, *) {
      [self.topEdgeEffect, self.bottomEdgeEffect, self.leftEdgeEffect, self.rightEdgeEffect].forEach { $0.isHidden = true }
    }
    // 水平划动状态下不允许垂直划动
    self.showsHorizontalScrollIndicator = false
    self.alwaysBounceHorizontal = true
    self.alwaysBounceVertical = false

    let gesture = UISwipeGestureRecognizer(target: self, action: #selector(downSwipeGesture(_:)))
    gesture.direction = .down
    self.addGestureRecognizer(gesture)

    combine()
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) {
    fatalError("init(coder:) has not been implemented")
  }

  @objc func downSwipeGesture(_ sender: CandidateWordsCollectionView) {
    if candidatesViewState.isCollapse() {
      keyboardContext.candidatesViewState = .expand
    }
  }

  override public func reloadData() {
    KeyTimes.shared.bar {
      hints = keyboardContext.hintLayout
      heightOfWords = heightOfToolbarForWords
      if currentUserInputKey != rimeContext.userInputKey { limit = Self.batch }
      shown = inOrderOfDisplay(rimeContext.suggestions)
      layOutAgain()
    }
  }

  private func layOutAgain() {
    rowLayouts = nil
    widths = [:]
    super.reloadData()
  }

  private func showMore() {
    guard limit < shown.count else { return }
    limit += Self.batch
    layOutAgain()
  }

  func setupStyle(_ style: CandidateBarStyle) {
    self.style = style
    self.reloadData()
  }

  func combine() {
    self.rimeContext.$suggestions
      .receive(on: DispatchQueue.main)
      .sink { [weak self] suggestions in
        guard let self = self else { return }
        self.reloadData()
        if self.currentUserInputKey != self.rimeContext.userInputKey {
          self.currentUserInputKey = self.rimeContext.userInputKey
          if !suggestions.isEmpty {
            if self.candidatesViewState.isCollapse() {
              self.scrollToItem(at: IndexPath(item: 0, section: 0), at: .right, animated: false)
            } else {
              self.scrollToItem(at: IndexPath(item: 0, section: 0), at: .top, animated: false)
            }
            return
          }
        }

        if suggestions.isEmpty, self.candidatesViewState != .collapse {
          self.candidatesViewState = .collapse
          self.keyboardContext.candidatesViewState = .collapse
          changeLayout(.collapse)
        }
      }
      .store(in: &subscriptions)

    keyboardContext.$candidatesViewState
      .receive(on: DispatchQueue.main)
      .sink { [weak self] state in
        guard let self = self else { return }
        guard self.candidatesViewState != state else { return }
        self.candidatesViewState = state
        changeLayout(state)
      }
      .store(in: &subscriptions)
  }

  func changeLayout(_ state: CandidateBarView.State) {
    // 两种状态下同一个候选的提示行可能不同
    defer { reloadData() }
    if state.isCollapse() {
      setCollectionViewLayout(self.horizontalLayout, animated: false) { [unowned self] _ in
        self.alwaysBounceHorizontal = true
        self.alwaysBounceVertical = false
        self.contentOffset = .zero
      }
    } else {
      setCollectionViewLayout(self.verticalLayout, animated: false) { [unowned self] _ in
        self.alwaysBounceHorizontal = false
        self.alwaysBounceVertical = true
        self.contentOffset = .zero
      }
    }
  }
}

// MARK: - UICollectionViewDataSource

extension CandidateWordsCollectionView: UICollectionViewDataSource {
  public func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
    laidOut.count
  }

  public func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
    let toolbarConfig = keyboardContext.hamsterConfiguration?.toolbar
    let showIndex = toolbarConfig?.displayIndexOfCandidateWord
    let cell = collectionView.dequeueReusableCell(withReuseIdentifier: CandidateWordCell.identifier, for: indexPath)
    if let cell = cell as? CandidateWordCell, indexPath.item < shown.count {
      let candidate = shown[indexPath.item]
      KeyTimes.shared.bar {
        cell.updateWithCandidateSuggestion(
          candidate, style: style, showIndex: showIndex, hints: hintLayout(at: indexPath.item)
        )
      }
    }
    return cell
  }
}

// MAKE: - UICollectionViewDelegate

extension CandidateWordsCollectionView: UICollectionViewDelegate {
  /// 向下划动到达阈值时获取下一页数据
//  public func scrollViewDidScroll(_ scrollView: UIScrollView) {
//    let threshold: CGFloat = 50.0
//    let contentOffset = scrollView.contentOffset.y
//    let maximumOffset = scrollView.contentSize.height - scrollView.frame.size.height
//    if (maximumOffset - contentOffset <= threshold) && (maximumOffset - contentOffset != -5.0) {
//      rimeContext.nextPage()
//    }
//  }
  public func collectionView(_ collectionView: UICollectionView, willDisplay cell: UICollectionViewCell, forItemAt indexPath: IndexPath) {
    guard indexPath.item + 1 >= laidOut.count else { return }
    if limit < shown.count {
      DispatchQueue.main.async { [weak self] in self?.showMore() }
    } else {
      rimeContext.nextPage()
    }
  }

  public func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
    guard let _ = collectionView.cellForItem(at: indexPath), indexPath.item < shown.count else { return }
    // 用于触发反馈
    actionHandler.handle(.press, on: .character(""))
    self.rimeContext.selectCandidate(index: shown[indexPath.item].index)
  }

  public func collectionView(_ collectionView: UICollectionView, didHighlightItemAt indexPath: IndexPath) {
    if let cell = collectionView.cellForItem(at: indexPath) {
      cell.isHighlighted = true
    }
  }
}

// MAKE: - UICollectionViewDelegateFlowLayout

extension CandidateWordsCollectionView: UICollectionViewDelegateFlowLayout {
  public func collectionView(_ collectionView: UICollectionView, layout collectionViewLayout: UICollectionViewLayout, insetForSectionAt section: Int) -> UIEdgeInsets {
    return UIEdgeInsets(top: 6, left: 0, bottom: 0, right: 0)
  }

  // 询问委托一个部分连续的行或列之间的间距。
  // 对于一个垂直滚动的网格，这个值表示连续的行之间的最小间距。
  // 对于一个水平滚动的网格，这个值代表连续的列之间的最小间距。
  // 这个间距不应用于标题和第一行之间的空间或最后一行和页脚之间的空间。
  public func collectionView(_ collectionView: UICollectionView, layout collectionViewLayout: UICollectionViewLayout, minimumLineSpacingForSectionAt section: Int) -> CGFloat {
    return candidatesViewState.isCollapse() ? 1 : 3
  }

  // 向委托询问某部分的行或列中连续项目之间的间距。
  // 你对这个方法的实现可以返回一个固定的值或者为每个部分返回不同的间距值。
  // 对于一个垂直滚动的网格，这个值代表了同一行中项目之间的最小间距。
  // 对于一个水平滚动的网格，这个值代表同一列中项目之间的最小间距。
  // 这个间距是用来计算单行可以容纳多少个项目的，但是在确定了项目的数量之后，实际的间距可能会被向上调整。
  public func collectionView(_ collectionView: UICollectionView, layout collectionViewLayout: UICollectionViewLayout, minimumInteritemSpacingForSectionAt section: Int) -> CGFloat {
    let isVerticalLayout: Bool = !self.candidatesViewState.isCollapse()
    if isVerticalLayout {
      return 1
    }
    return 5
  }

  public func collectionView(_ collectionView: UICollectionView, layout collectionViewLayout: UICollectionViewLayout, sizeForItemAt indexPath: IndexPath) -> CGSize {
    guard indexPath.item < shown.count else { return .zero }
    return KeyTimes.shared.bar { size(of: indexPath) }
  }

  private func size(of indexPath: IndexPath) -> CGSize {
    let hidden = hints.hintRows - hintLayout(at: indexPath.item).hintRows
    let width = widths[indexPath.item] ?? width(of: shown[indexPath.item], hints: hints, isVerticalLayout: !candidatesViewState.isCollapse())
    widths[indexPath.item] = width
    return CGSize(
      width: width,
      height: heightOfWords - CGFloat(hidden) * ceil(style.candidateCommentFont.lineHeight)
    )
  }

  private func width(of candidate: CandidateSuggestion, hints: CandidateHintLayout, isVerticalLayout: Bool) -> CGFloat {
    let toolbarConfig = keyboardContext.hamsterConfiguration?.toolbar
    let showIndex = toolbarConfig?.displayIndexOfCandidateWord ?? false

    // 为 cell 内容增加左右间距, 对应 cell 的 leading, trailing 的约束
    let intrinsicHorizontalMargin = CandidateSuggestion.marginOfCell

    // 60 为下拉状态按钮宽度, 220 是 横屏时需要减去全面屏两侧的宽度(注意：这里忽略的非全面屏)
    let maxWidth: CGFloat = UIScreen.main.bounds.width - ((self.window?.screen.interfaceOrientation == .portrait) ? 60 : 220)

    let attributeString = candidate.attributeString(showIndex: showIndex, hints: hints, style: style)

    // 60 是下拉箭头按键的宽度，垂直滑动的 label 在超出宽度时，文字折叠
    let targetWidth: CGFloat = maxWidth - (isVerticalLayout ? 60 : 0)

    var titleLabelSize = UILabel.estimatedAttributeSize(attributeString, targetSize: CGSize(width: targetWidth, height: 0))

    if attributeString.string.count == 1, let minWidth = UILabel.fontSizeAndMinWidthMapping[style.candidateTextFont.pointSize] {
      titleLabelSize.width = minWidth
    }

    let width = candidate.stackedWidth(title: titleLabelSize.width, hints: hints, style: style, whole: isVerticalLayout) + intrinsicHorizontalMargin
    // 垂直布局下，cell 宽度不能大于屏幕宽度
    return isVerticalLayout ? min(width, maxWidth) : width
  }

  // MARK: - 国语字候选（tôi biết）放在第一行的最后

  /// RIME 把国语字排在喃字之后，常常要展开列表才能选到。把第一页中最靠前的一个移到候选栏能完整显示的最后一个位置；
  /// 首选不变，其他候选的先后不变
  private func inOrderOfDisplay(_ candidates: [CandidateSuggestion]) -> [CandidateSuggestion] {
    let firstPage = candidates.prefix(rimeContext.maximumNumberOfCandidateWords)
    guard bounds.width > 0, let from = firstPage.firstIndex(where: \.isPlainVietnamese), from > 0 else { return candidates }
    var result = candidates
    let vietnamese = result.remove(at: from)
    let spacing: CGFloat = 1
    var used = width(of: vietnamese, hints: hints, isVerticalLayout: false)
    var place = 0
    while place < result.count {
      used += spacing + width(of: result[place], hints: hints, isVerticalLayout: false)
      if place > 0, used > bounds.width { break }
      place += 1
    }
    result.insert(vietnamese, at: place)
    return result
  }

  // MARK: - 展开的列表：一行候选都没有内容的提示行不显示

  private struct RowKey: Equatable {
    let width: CGFloat
    let hints: CandidateHintLayout
  }

  /// 收起的候选栏高度固定，使用完整的布局；展开的列表中，同一行的候选都没有的提示行去掉
  private func hintLayout(at item: Int) -> CandidateHintLayout {
    guard !candidatesViewState.isCollapse() else { return hints }
    let key = RowKey(width: bounds.width, hints: hints)
    if rowLayouts?.key != key { rowLayouts = (key, layouts(for: key)) }
    guard let layouts = rowLayouts?.layouts, item < layouts.count else { return hints }
    return layouts[item]
  }

  /// 与 UICollectionViewFlowLayout 相同的排法：放得下就在同一行，间距为 1
  private func layouts(for key: RowKey) -> [CandidateHintLayout] {
    var rows: [[CandidateSuggestion]] = []
    var used: CGFloat = 0
    for candidate in laidOut {
      let width = width(of: candidate, hints: key.hints, isVerticalLayout: true)
      if rows.isEmpty || used + 1 + width > key.width {
        rows.append([candidate])
        used = width
      } else {
        rows[rows.count - 1].append(candidate)
        used += 1 + width
      }
    }
    return rows.flatMap { row in Array(repeating: key.hints.withoutEmptyRows(in: row), count: row.count) }
  }
}

private extension CandidateSuggestion {
  /// 国语字：没有汉字，提示是它的喃字，或带有越南语的声调符号。拼音方案中的英文单词不是
  var isPlainVietnamese: Bool {
    let letters = title.unicodeScalars.filter { $0.properties.isAlphabetic }
    guard !letters.isEmpty, letters.allSatisfy({ $0.value < 0x250 || (0x1E00 ... 0x1EFF).contains($0.value) }) else { return false }
    return !textsWithEntry.isEmpty || letters.contains { $0.value > 0x7F }
  }
}

private extension CandidateHintLayout {
  func withoutEmptyRows(in candidates: [CandidateSuggestion]) -> CandidateHintLayout {
    func occupied(at place: Place) -> [Int] {
      let texts = candidates.map { $0.hints(at: place, of: self) }
      return (0 ..< rowCount(at: place)).filter { row in texts.contains { !$0[row].isEmpty } }
    }
    return retainingRows(above: occupied(at: \.above), below: occupied(at: \.below))
  }
}

public extension UILabel {
  /// 字体大小与最小宽度映射
  /// 最小宽度是由单个 emoji 表情计算得出, 比如：🉐，
  /// 因为单个 emoji 表情的宽度比单个汉字的宽度大，所以使用 emoji 作为最小宽度
  /// key: 字体大小
  /// value: 最小宽度
  static let fontSizeAndMinWidthMapping: [CGFloat: CGFloat] = [
    10: 14,
    11: 16,
    12: 17,
    13: 19,
    14: 20,
    15: 21,
    16: 23,
    17: 23,
    18: 24,
    19: 24,
    20: 25,
    21: 26,
    22: 26,
    23: 27,
    24: 27,
    25: 28,
    26: 30,
    27: 31,
    28: 32,
    29: 33,
    30: 34,
  ]

  static var tempLabelForCalc: UILabel = {
    let label = UILabel()
    label.numberOfLines = 1
    return label
  }()

  static func estimatedSize(_ text: String, targetSize: CGSize = .zero, font: UIFont? = nil) -> CGSize {
    tempLabelForCalc.attributedText = nil
    tempLabelForCalc.text = text
    if let font = font {
      tempLabelForCalc.font = font
    }
    return tempLabelForCalc.sizeThatFits(targetSize)
  }

  static func estimatedAttributeSize(_ text: NSAttributedString, targetSize: CGSize = .zero) -> CGSize {
    tempLabelForCalc.text = nil
    tempLabelForCalc.attributedText = text
    return tempLabelForCalc.sizeThatFits(targetSize)
  }
}

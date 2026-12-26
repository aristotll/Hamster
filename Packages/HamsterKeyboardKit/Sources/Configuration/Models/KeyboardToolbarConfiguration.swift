//
//  KeyboardToolbarConfiguration.swift
//
//
//  Created by morse on 2023/6/30.
//

import Foundation

/// 键盘工具栏偏好
/// 工具栏包含候选栏，如果关闭工具栏，则候选文字不会显示
public struct KeyboardToolbarConfiguration: Codable, Hashable {
  /// 工具栏
  public var enableToolbar: Bool?

  /// 工具栏高度
  public var heightOfToolbar: Int?

  /// 显示应用图标按钮
  public var displayAppIconButton: Bool?

  /// 显示键盘收起键
  public var displayKeyboardDismissButton: Bool?

  /// 编码区高度
  /// 编码区：指待上屏区域
  public var heightOfCodingArea: Int?

  /// 编码区字体大小
  public var codingAreaFontSize: Int?

  /// 候选字索引大小
  public var candidateLabelFontSize: Int?

  /// 候选字字体大小
  /// 指候选列表中的字体大小
  public var candidateWordFontSize: Int?

  /// 候选备注字体大小
  public var candidateCommentFontSize: Int?

  /// 显示候选文字索引
  public var displayIndexOfCandidateWord: Bool?

  /// 显示候选文字 Comment 信息
  public var displayCommentOfCandidateWord: Bool?

  /// 提示的位置：上方 / 旁边 / 下方，见 CandidateHintLayout
  public var candidateHints: String?

  /// 有哪些提示：`jyutping 粤拼, vietnamese 越南语`
  public var candidateHintKinds: String?

  /// 可切换的布局，以分号分隔
  public var candidateLayouts: String?

  /// 释义的语言，如 en
  public var candidateDictLang: String?

  /// 可选的释义语言：`en English, id Indonesia`
  public var candidateDictLangs: String?

  /// 布局列表中的样例：`能力, jyutping:nang4 lik6`
  public var candidateSample: String?

  /// 划动分页开关，默认为 true，
  /// 关闭后为手动分页模式，即通过发送上一页/下一页按键，使 rime 翻页
  public var swipePaging: Bool?

  public init(
    enableToolbar: Bool? = nil,
    heightOfToolbar: Int? = nil,
    displayAppIconButton: Bool? = nil,
    displayKeyboardDismissButton: Bool? = nil,
    heightOfCodingArea: Int? = nil,
    codingAreaFontSize: Int? = nil,
    candidateLabelFontSize: Int? = nil,
    candidateWordFontSize: Int? = nil,
    candidateCommentFontSize: Int? = nil,
    displayIndexOfCandidateWord: Bool? = nil,
    displayCommentOfCandidateWord: Bool? = nil,
    candidateHints: String? = nil,
    candidateHintKinds: String? = nil,
    candidateLayouts: String? = nil,
    candidateDictLang: String? = nil,
    candidateDictLangs: String? = nil,
    candidateSample: String? = nil,
    swipePaging: Bool? = nil)
  {
    self.enableToolbar = enableToolbar
    self.heightOfToolbar = heightOfToolbar
    self.displayAppIconButton = displayAppIconButton
    self.displayKeyboardDismissButton = displayKeyboardDismissButton
    self.heightOfCodingArea = heightOfCodingArea
    self.codingAreaFontSize = codingAreaFontSize
    self.candidateLabelFontSize = candidateLabelFontSize
    self.candidateWordFontSize = candidateWordFontSize
    self.candidateCommentFontSize = candidateCommentFontSize
    self.displayIndexOfCandidateWord = displayIndexOfCandidateWord
    self.displayCommentOfCandidateWord = displayCommentOfCandidateWord
    self.candidateHints = candidateHints
    self.candidateHintKinds = candidateHintKinds
    self.candidateLayouts = candidateLayouts
    self.candidateDictLang = candidateDictLang
    self.candidateDictLangs = candidateDictLangs
    self.candidateSample = candidateSample
    self.swipePaging = swipePaging
  }

  public init(from decoder: Decoder) throws {
    let container = try decoder.container(keyedBy: CodingKeys.self)
    self.enableToolbar = try container.decodeIfPresent(Bool.self, forKey: .enableToolbar)
    self.heightOfToolbar = try container.decodeIfPresent(Int.self, forKey: .heightOfToolbar)
    self.displayAppIconButton = try container.decodeIfPresent(Bool.self, forKey: .displayAppIconButton)
    self.displayKeyboardDismissButton = try container.decodeIfPresent(Bool.self, forKey: .displayKeyboardDismissButton)
    self.heightOfCodingArea = try container.decodeIfPresent(Int.self, forKey: .heightOfCodingArea)
    self.candidateLabelFontSize = try container.decodeIfPresent(Int.self, forKey: .candidateLabelFontSize)
    self.codingAreaFontSize = try container.decodeIfPresent(Int.self, forKey: .codingAreaFontSize)
    self.candidateWordFontSize = try container.decodeIfPresent(Int.self, forKey: .candidateWordFontSize)
    self.candidateCommentFontSize = try container.decodeIfPresent(Int.self, forKey: .candidateCommentFontSize)
    self.displayIndexOfCandidateWord = try container.decodeIfPresent(Bool.self, forKey: .displayIndexOfCandidateWord)
    self.displayCommentOfCandidateWord = try container.decodeIfPresent(Bool.self, forKey: .displayCommentOfCandidateWord)
    self.candidateHints = try container.decodeIfPresent(String.self, forKey: .candidateHints)
    self.candidateHintKinds = try container.decodeIfPresent(String.self, forKey: .candidateHintKinds)
    self.candidateLayouts = try container.decodeIfPresent(String.self, forKey: .candidateLayouts)
    self.candidateDictLang = try container.decodeIfPresent(String.self, forKey: .candidateDictLang)
    self.candidateDictLangs = try container.decodeIfPresent(String.self, forKey: .candidateDictLangs)
    self.candidateSample = try container.decodeIfPresent(String.self, forKey: .candidateSample)
    self.swipePaging = try container.decodeIfPresent(Bool.self, forKey: .swipePaging)
  }

  enum CodingKeys: CodingKey {
    case enableToolbar
    case heightOfToolbar
    case displayAppIconButton
    case displayKeyboardDismissButton
    case heightOfCodingArea
    case codingAreaFontSize
    case candidateLabelFontSize
    case candidateWordFontSize
    case candidateCommentFontSize
    case displayIndexOfCandidateWord
    case displayCommentOfCandidateWord
    case candidateHints
    case candidateHintKinds
    case candidateLayouts
    case candidateDictLang
    case candidateDictLangs
    case candidateSample
    case swipePaging
  }

  public func encode(to encoder: Encoder) throws {
    var container = encoder.container(keyedBy: CodingKeys.self)
    try container.encodeIfPresent(self.enableToolbar, forKey: .enableToolbar)
    try container.encodeIfPresent(self.heightOfToolbar, forKey: .heightOfToolbar)
    try container.encodeIfPresent(self.displayAppIconButton, forKey: .displayAppIconButton)
    try container.encodeIfPresent(self.displayKeyboardDismissButton, forKey: .displayKeyboardDismissButton)
    try container.encodeIfPresent(self.heightOfCodingArea, forKey: .heightOfCodingArea)
    try container.encodeIfPresent(self.codingAreaFontSize, forKey: .codingAreaFontSize)
    try container.encodeIfPresent(self.candidateLabelFontSize, forKey: .candidateLabelFontSize)
    try container.encodeIfPresent(self.candidateWordFontSize, forKey: .candidateWordFontSize)
    try container.encodeIfPresent(self.candidateCommentFontSize, forKey: .candidateCommentFontSize)
    try container.encodeIfPresent(self.displayIndexOfCandidateWord, forKey: .displayIndexOfCandidateWord)
    try container.encodeIfPresent(self.displayCommentOfCandidateWord, forKey: .displayCommentOfCandidateWord)
    try container.encodeIfPresent(self.candidateHints, forKey: .candidateHints)
    try container.encodeIfPresent(self.candidateHintKinds, forKey: .candidateHintKinds)
    try container.encodeIfPresent(self.candidateLayouts, forKey: .candidateLayouts)
    try container.encodeIfPresent(self.candidateDictLang, forKey: .candidateDictLang)
    try container.encodeIfPresent(self.candidateDictLangs, forKey: .candidateDictLangs)
    try container.encodeIfPresent(self.candidateSample, forKey: .candidateSample)
    try container.encodeIfPresent(self.swipePaging, forKey: .swipePaging)
  }
}

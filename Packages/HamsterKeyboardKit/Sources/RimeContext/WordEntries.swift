//
//  WordEntries.swift
//
//  候选文字的词条在手机上的位置，与候选可查的文字。查找与内容和 Mac 共用，见 rime/dict_display/DictEntry.swift
//

import Foundation
import HamsterKit

extension DictEntries {
  static var folder: URL { FileManager.appGroupUserDataDirectoryURL }
  static var onPhone: DictEntries? { DictEntries(url: folder.appendingPathComponent("hint_lists/entries.tsv")) }

  /// 越南语词有词条时只用它；否则用每段文字的词条
  func entries(for texts: [String]) -> [DictEntry] {
    let vietnamese = texts.first.map { $0.hasPrefix(DictEntry.vietnamese) ? all($0) : [] } ?? []
    return vietnamese.isEmpty ? texts.flatMap(all) : vietnamese
  }
}

public extension CandidateSuggestion {
  static let didAskForEntry = Notification.Name("CandidateSuggestion.didAskForEntry")

  /// 可查词条的文字。候选可能显示为简体，词条按过滤器注明的原字（word）；越南语候选查越南语词本身，
  /// 没有时才查它写作的汉字、喃字
  var textsWithEntry: [String] {
    let written = writtenTexts
    let isVietnamese = text.unicodeScalars.contains { $0.properties.isAlphabetic && $0.value < 0x2E80 }
      && written.first?.unicodeScalars.first?.properties.isIdeographic == true
    return isVietnamese ? [DictEntry.vietnamese + text.trimmingCharacters(in: .whitespaces)] + written : written
  }

  private var writtenTexts: [String] {
    let comment = subtitle ?? ""
    guard comment.first == Self.commentLineMark else {
      let isHan = !comment.isEmpty && comment.unicodeScalars.allSatisfy { $0 == " " || $0.properties.isIdeographic }
      return isHan ? comment.components(separatedBy: " ").filter { !$0.isEmpty } : []
    }
    let field = comment.split(separator: Self.commentLineMark).first { $0.hasPrefix("word:") }
    return field.map { [String($0.dropFirst("word:".count))] } ?? []
  }
}

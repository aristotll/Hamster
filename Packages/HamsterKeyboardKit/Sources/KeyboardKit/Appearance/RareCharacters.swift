//
//  RareCharacters.swift
//
//  系统字体没有的喃字（显示为方框问号）改用随键盘附带的字体，见 scripts/rime/nom_font.py。
//  只有这些字用它，其他文字的字体不变：不能作为整行文字的后备字体，否则装有同类字体的手机上普通汉字也会改变
//

import CoreText
import UIKit

private enum RareCharacters {
  /// 随键盘附带的喃字字体（名称是它独有的），只含词库中 iOS 缺少的字。整个进程只登记一次
  static let font: UIFontDescriptor? = {
    guard let url = Bundle.hamsterKeyboard.url(forResource: "NomNaTong-Rare", withExtension: "otf"),
          let found = CTFontManagerCreateFontDescriptorsFromURL(url as CFURL) as? [CTFontDescriptor],
          let font = found.first,
          let name = CTFontDescriptorCopyAttribute(font, kCTFontNameAttribute) as? String
    else { return nil }
    // 已登记过时返回 false，字体同样可用
    CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
    return UIFontDescriptor(name: name, size: 0)
  }()

  static let all: CharacterSet = font.map { CTFontCopyCharacterSet(UIFont(descriptor: $0, size: 12)) as CharacterSet } ?? []
}

extension NSAttributedString {
  /// 同 `init(string:attributes:)`，其中系统字体没有的喃字改用附带的字体。行高仍是原字体的
  static func withRareCharacters(_ text: String, _ attributes: [NSAttributedString.Key: Any]) -> NSAttributedString {
    let result = NSMutableAttributedString(string: text, attributes: attributes)
    guard let rare = RareCharacters.font, let font = attributes[.font] as? UIFont else { return result }
    var position = 0
    for scalar in text.unicodeScalars {
      let length = UTF16.width(scalar)
      if RareCharacters.all.contains(scalar) {
        let other = UIFont(descriptor: font.fontDescriptor.addingAttributes([.cascadeList: [rare]]), size: font.pointSize)
        result.addAttribute(.font, value: other, range: NSRange(location: position, length: length))
      }
      position += length
    }
    return result
  }
}

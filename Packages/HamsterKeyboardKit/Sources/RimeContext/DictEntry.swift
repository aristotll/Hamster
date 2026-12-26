// The dictionary entry, for whatever shows it: the window of the Mac (rime/dict_window/main.swift) and the ⓘ panel
// of our phone keyboard (WordEntryView.swift of our Hamster fork). Both compile this same file; it needs Foundation only.
//
//   DictEntries   finds words in hint_lists/entries.tsv (scripts/rime/word_entries.py), which is sorted by bytes and
//                 searched on disk, never read into memory
//   DictPage      everything one look at the dictionary shows, in the characters chosen: what a display is given
//   DictPage.pieces   the page as plain text with sizes and links, for the native display 原样
//   DictPage.json     the page for the HTML designs (page.js, `DictPage.show`)
//   DictDisplay   the HTML page of all designs, made by scripts/rime/dict_display.py

import Foundation

struct DictEntry {
  struct Section {
    let title: String
    let lines: [String]
  }

  /// Before a Vietnamese word, which has a row of its own, apart from the English can and to; never shown.
  static let vietnamese = "vi:"

  let word: String
  let summary: String
  let sections: [Section]

  var shown: String { word.hasPrefix(Self.vietnamese) ? String(word.dropFirst(Self.vietnamese.count)) : word }
  var isEnglish: Bool { word == shown && word.unicodeScalars.allSatisfy(\.isASCII) }
  var isHan: Bool { word == shown && !isEnglish }
}

struct DictEntries {
  private static let longestWord = 8
  private let data: Data

  init?(url: URL) {
    guard let data = try? Data(contentsOf: url, options: .alwaysMapped), !data.isEmpty else { return nil }
    self.data = data
  }

  func one(_ word: String) -> DictEntry? {
    guard !word.isEmpty, let (entry, _) = line(at: first(notBefore: Array(word.utf8))), entry.word == word else { return nil }
    return entry
  }

  /// The entry of the text, else of the longest words it is made of.
  func all(_ text: String) -> [DictEntry] {
    if let entry = one(text) ?? one(text.lowercased()) { return [entry] }
    if text.hasPrefix(DictEntry.vietnamese) {
      // The longest from the start: người ta đi -> người ta, đi.
      let syllables = text.dropFirst(DictEntry.vietnamese.count).lowercased().split(separator: " ").map(String.init)
      return longest(syllables) { DictEntry.vietnamese + $0.joined(separator: " ") }
    }
    // Letters with marks are never cut into words of single letters.
    if text.unicodeScalars.contains(where: { $0.properties.isAlphabetic && $0.value < 0x2E80 }) {
      return text.split(separator: " ").compactMap { one($0.lowercased()) }
    }
    return longest(text.map(String.init)) { $0.joined() }
  }

  /// The words that begin with this one.
  func related(to word: String, limit: Int = 24) -> [DictEntry] {
    // A Vietnamese word goes on with another syllable: tuệ is no more of tu.
    let word = word.hasPrefix(DictEntry.vietnamese) ? word + " " : word
    var start = first(notBefore: Array(word.utf8)), found: [DictEntry] = []
    while found.count < limit, let (entry, next) = line(at: start), entry.word.hasPrefix(word) {
      if entry.word != word { found.append(entry) }
      start = next
    }
    return found
  }

  private func longest(_ parts: [String], join: (ArraySlice<String>) -> String) -> [DictEntry] {
    var found: [DictEntry] = [], at = 0
    while at < parts.count {
      var length = min(Self.longestWord, parts.count - at), match: DictEntry?
      while length > 0 {
        match = one(join(parts[at ..< at + length]))
        if match != nil { break }
        length -= 1
      }
      if let match, !found.contains(where: { $0.word == match.word }) { found.append(match) }
      at += max(length, 1)
    }
    return found
  }

  private func first(notBefore key: [UInt8]) -> Int {
    var low = 0, high = data.count
    while low < high {
      let middle = (low + high) / 2
      let start = data[low ..< middle].lastIndex(of: 10).map { $0 + 1 } ?? low
      let end = data[middle...].firstIndex(of: 10) ?? data.count
      if data[start ..< end].prefix(while: { $0 != 9 }).lexicographicallyPrecedes(key) { low = end + 1 } else { high = start }
    }
    return min(low, data.count)
  }

  private func line(at start: Int) -> (DictEntry, Int)? {
    guard start < data.count else { return nil }
    let end = data[start...].firstIndex(of: 10) ?? data.count
    let cells = String(decoding: data[start ..< end], as: UTF8.self).components(separatedBy: "\t")
    guard cells.count > 1 else { return nil }
    let sections = cells.dropFirst(2).map { cell -> DictEntry.Section in
      let lines = cell.components(separatedBy: "\u{1f}")
      return .init(title: lines[0], lines: Array(lines.dropFirst()))
    }
    return (DictEntry(word: cells[0], summary: cells[1], sections: sections), end + 1)
  }
}

struct DictPage: Encodable {
  struct Section: Encodable {
    /// `name` as the dictionary has it, for the designs to know the language by; `title` as shown.
    let name, title: String
    let lines: [String]
  }

  struct Entry: Encodable {
    let word, shown: String
    let sections: [Section]
  }

  struct Link: Encodable {
    let word, shown, summary: String
  }

  let entries: [Entry]
  let characters, related: [Link]
  let missing, charactersTitle, relatedTitle: String
  /// The headings are in traditional characters; the designs then write the names of the languages so too.
  let traditional: Bool

  /// `titles`: the headings follow the choice of characters as well.
  init(_ found: [DictEntry], in dictionary: DictEntries?, simplified: Bool, titles: Bool = true) {
    /// Only the English-Chinese lines, the names of the Taiwanese spellings and our own headings are in simplified
    /// characters. The others are traditional already, and turned again would lose their own (里 -> 裏). Japanese stays.
    func converted(_ text: String, in section: String = "") -> String {
      if section.hasPrefix("日语") || !simplified && !["英汉", "台语"].contains(section) { return text }
      return text.applyingTransform(.init(simplified ? "Hant-Hans" : "Hans-Hant"), reverse: false) ?? text
    }
    func own(_ text: String) -> String { titles ? converted(text, in: "英汉") : text }
    func link(_ entry: DictEntry) -> Link {
      // What an English word shows after itself is its first line of 英汉.
      Link(word: entry.word, shown: converted(entry.shown), summary: converted(entry.summary, in: entry.isEnglish ? "英汉" : ""))
    }
    entries = found.map { entry in
      Entry(word: entry.word, shown: converted(entry.shown), sections: entry.sections.map { section in
        Section(name: section.title, title: own(section.title), lines: section.lines.map { converted($0, in: section.title) })
      })
    }
    let only = found.count == 1 ? found.first : nil
    characters = only.map { $0.isHan && $0.word.count > 1 ? $0.word.compactMap { dictionary?.one(String($0)) }.map(link) : [] } ?? []
    related = only.map { (dictionary?.related(to: $0.word) ?? []).map(link) } ?? []
    traditional = titles && !simplified
    missing = own("词库里没有这个词的词条。")
    charactersTitle = own("逐字")
    relatedTitle = own("相关词")
  }

  var json: String {
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
    return (try? encoder.encode(self)).map { String(decoding: $0, as: UTF8.self) } ?? "{}"
  }

  /// A run of the native text. A `link` opens the entry of `word`.
  struct Piece {
    enum Kind { case word, heading, line, link, summary, missing }
    let kind: Kind
    let text: String
    var word: String?
  }

  var pieces: [Piece] {
    var found: [Piece] = entries.isEmpty ? [.init(kind: .missing, text: missing + "\n")] : []
    for entry in entries {
      found.append(.init(kind: .word, text: entry.shown + "\n"))
      for section in entry.sections {
        found.append(.init(kind: .heading, text: section.title + "\n"))
        found += section.lines.map { .init(kind: .line, text: $0 + "\n") }
      }
    }
    for (title, links) in [(charactersTitle, characters), (relatedTitle, related)] where !links.isEmpty {
      found.append(.init(kind: .heading, text: title + "\n"))
      for link in links {
        found.append(.init(kind: .link, text: link.shown, word: link.word))
        found.append(.init(kind: .summary, text: "  " + link.summary + "\n"))
      }
    }
    return found
  }
}

/// The HTML page beside the dictionary in Rime's folder. Without it, or with the design 原样, a display is native text.
struct DictDisplay {
  static let plain = "plain"
  static let path = "dict_display/page.html"
  /// Where the page is said to be: nothing is loaded from the net, the scheme is answered by the display itself.
  static let scheme = "dict"
  static let address = "dict://display/page.html"
  static let handler = "dict"

  let html: Data

  init?(folder: URL) {
    guard let html = try? Data(contentsOf: folder.appendingPathComponent(Self.path)), !html.isEmpty else { return nil }
    self.html = html
  }

  /// `picking`: the list of designs first. `ownBar`: the page draws the button that opens it.
  static func script(_ page: DictPage, design: String, picking: Bool = false, ownBar: Bool) -> String {
    let options = ["design": design, "picking": picking ? "1" : "", "bar": ownBar ? "1" : ""]
    let text = (try? JSONEncoder().encode(options)).map { String(decoding: $0, as: UTF8.self) } ?? "{}"
    return "void DictPage.show(\(page.json), \(text))"
  }

  /// What the page says: a word to open, or a design that was chosen.
  enum Message {
    case open(String), design(String), confirm

    init?(_ body: Any) {
      guard let said = body as? [String: Any] else { return nil }
      if said["confirm"] as? Bool == true { self = .confirm }
      else if let word = said["open"] as? String, !word.isEmpty { self = .open(word) }
      else if let design = said["design"] as? String, design.range(of: "^[a-z_]{1,30}$", options: .regularExpression) != nil { self = .design(design) }
      else { return nil }
    }
  }
}

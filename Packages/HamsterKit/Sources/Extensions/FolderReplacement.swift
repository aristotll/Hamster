import Foundation

// 键盘与应用共用一个文件夹。以前是先删除、再复制：中途停下（锁屏、切换应用、键盘正在写入），键盘就只剩半个文件夹，
// 没有 lua 与 build，什么都打不出来（2026-12-25）。现在先在旁边备好完整的一份，再一步对调；键盘看到的始终是完整的。

public extension FileManager {
  /// 以 src 的副本替换 dst。返回原来的文件夹现在的位置，由调用者删除
  static func replaceDirectory(src: URL, dst: URL) throws -> URL? {
    let fm = FileManager.default
    let incoming = dst.appendingPathExtension("incoming")
    let previous = dst.appendingPathExtension("previous")
    try fm.createDirectory(at: dst.deletingLastPathComponent(), withIntermediateDirectories: true)
    for stale in [incoming, previous] where fm.fileExists(atPath: stale.path) {
      try fm.removeItem(at: stale)
    }
    do {
      try fm.copyItem(at: src, to: incoming)
    } catch {
      try? fm.removeItem(at: incoming)
      throw error
    }
    guard fm.fileExists(atPath: dst.path) else {
      try fm.moveItem(at: incoming, to: dst)
      return nil
    }
    guard renamex_np(incoming.path, dst.path, UInt32(RENAME_SWAP)) == 0 else {
      throw CocoaError(.fileWriteUnknown, userInfo: [NSFilePathErrorKey: dst.path, NSUnderlyingErrorKey: POSIXError(.init(rawValue: errno) ?? .EIO)])
    }
    try fm.moveItem(at: incoming, to: previous)
    return previous
  }

  /// 用户输入产生的文件：Rime 的用户词典（文件夹）、English 方案记住的词与打字记录
  static func learnedWords(in directory: URL) -> [URL] {
    let content = (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? []
    return content.filter { $0.pathExtension == "userdb" || ["english_typed.txt", "typing_log"].contains($0.lastPathComponent) }
  }

  /// 以 src 替换 dst，但保留 dst 中用户输入产生的文件
  /// keepOlder: src 也有同名文件时，仍保留 dst 原有的
  static func replaceKeepingLearned(override: Bool, src: URL, dst: URL, keepOlder: Bool) throws {
    let fm = FileManager.default
    if !override, fm.fileExists(atPath: dst.path) { return }
    // 上次中断时留在一旁的。它们先于 dst 中的：中断之后键盘在那里新建的词典是空的
    let aside = dst.deletingLastPathComponent().appendingPathComponent("LearnedWords", isDirectory: true)
    let interrupted = learnedWords(in: dst.appendingPathExtension("previous"))
    if !interrupted.isEmpty {
      try fm.createDirectory(at: aside, withIntermediateDirectories: true)
      for item in interrupted {
        let kept = aside.appendingPathComponent(item.lastPathComponent)
        if !fm.fileExists(atPath: kept.path) { try fm.moveItem(at: item, to: kept) }
      }
    }
    let previous = try replaceDirectory(src: src, dst: dst)
    var settled = Set<String>()
    for kept in learnedWords(in: aside) + (previous.map(learnedWords) ?? []) where settled.insert(kept.lastPathComponent).inserted {
      let place = dst.appendingPathComponent(kept.lastPathComponent)
      if fm.fileExists(atPath: place.path) {
        guard keepOlder else { continue }
        try fm.removeItem(at: place)
      }
      try fm.moveItem(at: kept, to: place)
    }
    try? fm.removeItem(at: aside)
    if let previous { try? fm.removeItem(at: previous) }
  }
}

//
//  KeyTimes.swift
//
//  每个按键从手指离开到画面更新用了多久，以及用在哪里。typing_log.lua 只知道 RIME 的时间：2026-12-26 的版本
//  RIME 每键只需十几毫秒，候选栏却要近一秒，记录里看不出来（用户要求，2026-12-26）
//

import Foundation
import HamsterKit

/// 每次输入写一行 `typing_log/keys-<日期>.jsonl`，与打字记录在同一文件夹，由 `b rime-log --phone` 取回。只在主线程使用
///
///   t  时间    s  方案    i  编码    m  键盘还能使用的内存（MB）
///   k  每个按键 [等待, RIME, 候选栏, 全部]，毫秒。等待：手指离开后主线程仍在忙；候选栏：排版与填写候选；
///      全部：手指离开到画面更新，减去前三项的部分是系统的排版与绘制
///   e  "open"：键盘打开，ms 为到第一次画出的时间，r 为 RIME 启动的时间
public final class KeyTimes {
  public static let shared = KeyTimes()

  public struct Key {
    public var waited = 0.0, rime = 0.0, bar = 0.0, all = 0.0
    var list: [Int] { [waited, rime, bar, all].map { Int($0.rounded()) } }
  }

  private static let folder = FileManager.appGroupUserDataDirectoryURL.appendingPathComponent("typing_log", isDirectory: true)
  private static let pause = FileManager.appGroupUserDataDirectoryURL.appendingPathComponent("english_typed.pause")
  private static let days = 60
  private static let prefix = "keys-"

  /// 正在输入时每个按键画出后调用。有它时是在测试，不写记录
  public var onDrawn: ((Key) -> Void)?

  private let queue = DispatchQueue(label: "KeyTimes", qos: .utility)
  private var touchedAt: Double?
  private var current: (began: Double, key: Key)?
  private var keys: [Key] = []
  private var letters = "", schema = ""
  private var ended = false
  private var openedAt: Double?
  private var rimeStart = 0.0
  private var isWaiting = false

  private init() {}

  /// 与 UIEvent.timestamp 相同的时钟，秒
  private var now: Double { ProcessInfo.processInfo.systemUptime }

  // MARK: - 键盘报告

  /// 键盘开始打开
  func opening() {
    openedAt = now
    whenDrawn()
    queue.async { Self.clean() }
  }

  func rimeStarted(after milliseconds: Double) { rimeStart = milliseconds }

  /// `timestamp` 为正在处理的触摸事件的时间：主线程忙时，处理得比它晚。处理完后为 nil
  func touched(at timestamp: Double?) { touchedAt = timestamp }

  /// 一个按键交给 RIME 处理
  func key<Result>(schema: String, _ work: () -> Result) -> Result {
    let start = now
    // 触摸之外的按键（测试、连续删除）没有等待
    let began = touchedAt ?? start
    if ended { write() }
    self.schema = schema
    // 前一个按键还没有画出就来了下一个：前一个到此为止
    if current != nil { drawn() }
    current = (began, Key(waited: (start - began) * 1000))
    defer {
      current?.key.rime = (now - start) * 1000
      whenDrawn()
    }
    return work()
  }

  /// 按键之后的编码；空的是输入完毕
  func composing(_ text: String) {
    guard text.isEmpty else {
      // 删除之后仍是最长的：慢的可能是删掉的那一键
      if text.count >= letters.count { letters = text }
      return
    }
    ended = !keys.isEmpty || current != nil
    if ended, current == nil { write() }
  }

  /// 候选栏排版所用的时间
  func bar<Result>(_ work: () -> Result) -> Result {
    guard current != nil else { return work() }
    let start = now
    defer { current?.key.bar += (now - start) * 1000 }
    return work()
  }

  // MARK: - 画出之后

  /// 主线程空闲之前系统会更新画面（Core Animation 的次序是 2000000），之后就是画出的时间。候选栏在主队列中刷新，
  /// 所以先在同一队列中排在它后面：否则隔一键就会在刷新之前记下时间
  private func whenDrawn() {
    guard !isWaiting else { return }
    isWaiting = true
    DispatchQueue.main.async { [weak self] in self?.observeDrawing() }
  }

  private func observeDrawing() {
    let made = CFRunLoopObserverCreateWithHandler(nil, CFRunLoopActivity.beforeWaiting.rawValue, false, 3_000_000) { [weak self] _, _ in
      self?.isWaiting = false
      self?.drawn()
    }
    CFRunLoopAddObserver(CFRunLoopGetMain(), made, .commonModes)
  }

  private func drawn() {
    if let start = openedAt {
      openedAt = nil
      let line: [String: Any] = ["t": Int(Date().timeIntervalSince1970), "e": "open", "ms": Int((now - start) * 1000), "r": Int(rimeStart), "m": Self.memoryLeft]
      save(line)
    }
    guard var (began, key) = current else { return }
    current = nil
    key.all = (now - began) * 1000
    if let onDrawn = onDrawn {
      keys = []
      ended = false
      onDrawn(key)
      return
    }
    keys.append(key)
    if ended { write() }
  }

  private func write() {
    defer {
      keys = []
      letters = ""
      ended = false
    }
    guard !keys.isEmpty else { return }
    save(["t": Int(Date().timeIntervalSince1970), "s": schema, "i": letters, "k": keys.map(\.list), "m": Self.memoryLeft])
  }

  private static var memoryLeft: Int { Int(os_proc_available_memory()) / 1_048_576 }

  // MARK: - 文件

  /// 没有文件夹（与方案文件一起来）或测试暂停了记录时不写
  private func save(_ line: [String: Any]) {
    guard onDrawn == nil else { return }
    queue.async {
      if let till = (try? String(contentsOf: Self.pause, encoding: .utf8)).flatMap({ Double($0.trimmingCharacters(in: .whitespacesAndNewlines)) }),
         Date().timeIntervalSince1970 < till { return }
      guard var data = try? JSONSerialization.data(withJSONObject: line, options: [.sortedKeys, .withoutEscapingSlashes]) else { return }
      data.append(0x0A)
      let file = Self.folder.appendingPathComponent("\(Self.prefix)\(Self.day.string(from: Date())).jsonl")
      if let handle = try? FileHandle(forWritingTo: file) {
        defer { try? handle.close() }
        _ = try? handle.seekToEnd()
        try? handle.write(contentsOf: data)
      } else if FileManager.default.fileExists(atPath: Self.folder.path) {
        try? data.write(to: file)
      }
    }
  }

  private static let day: DateFormatter = {
    let format = DateFormatter()
    format.locale = Locale(identifier: "en_US_POSIX")
    format.dateFormat = "yyyy-MM-dd"
    return format
  }()

  private static func clean() {
    let first = prefix + day.string(from: Date().addingTimeInterval(-Double(days) * 86400))
    for name in (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
      where name.hasPrefix(prefix) && name.hasSuffix(".jsonl") && name < first {
      try? FileManager.default.removeItem(at: folder.appendingPathComponent(name))
    }
  }
}

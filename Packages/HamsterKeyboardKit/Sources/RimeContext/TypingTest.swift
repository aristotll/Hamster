//
//  TypingTest.swift
//
//  打字测试：应用的「打字测试」页面列出要打的内容，键盘自己一键一键打出来，记下候选、每键的时间与画面
//  （用户要求，2026-12-26）。对应电脑上的 `b rime-live`
//

import HamsterKit
import RimeKit
import UIKit

/// 应用与键盘是两个进程，用共享文件夹中的文件与系统通知往来
public enum TypingTest {
  /// 一项测试。`check`：first 为首选，shown 为前十个候选之一
  public struct Case: Codable, Hashable {
    public let schema, keys, check, expected: String
  }

  /// 方案文件夹中的 `typing_test.json`，与方案一起更新
  public struct Plan: Codable {
    /// 一个按键最多多少毫秒；方案切换后的第一键要读取词典，另有上限
    public let slow, slowFirst: Int
    public let cases: [Case]
  }

  public struct Result: Codable, Hashable {
    /// 前十个候选
    public var shown: [String] = []
    /// 每个按键 [等待, RIME, 候选栏, 全部]，毫秒，同 `KeyTimes`
    public var times: [[Int]] = []
    /// 切换方案之后的第一项
    public var opened = false
    public var picture = ""
    public var problem = ""

    public var slowest: [Int]? { times.max { $0[3] < $1[3] } }

    /// 没有问题时为 nil
    public func fault(of test: Case, in plan: Plan) -> String? {
      if !problem.isEmpty { return problem }
      let found = test.check == "first" ? Array(shown.prefix(1)) : shown
      // 越南语的词自带后面的空格
      if !found.contains(where: { $0.trimmingCharacters(in: .whitespaces) == test.expected }) { return "应为「\(test.expected)」" }
      for (number, key) in times.enumerated() {
        let most = opened && number == 0 ? plan.slowFirst : plan.slow
        if key[3] > most { return "太慢：\(key[3]) 毫秒，上限 \(most)" }
      }
      return nil
    }
  }

  public struct Request: Codable {
    public let id: String
    public let created: Date
    public let cases: [Case]
  }

  public struct Report: Codable {
    public var id: String
    public var cases: [Case]
    public var results: [Result] = []
    public var finished = false
    /// 键盘还能使用的内存（MB），测试中最少的一次
    public var memory = Int.max
  }

  public static let folder = FileManager.appGroupUserDataDirectoryURL.deletingLastPathComponent()
    .appendingPathComponent("TypingTest", isDirectory: true)
  private static let planFile = FileManager.appGroupUserDataDirectoryURL.appendingPathComponent("typing_test.json")
  static let requestFile = folder.appendingPathComponent("request.json")
  public static let reportFile = folder.appendingPathComponent("report.json")

  public static var plan: Plan? { read(planFile) }

  static func read<Value: Decodable>(_ file: URL) -> Value? {
    (try? Data(contentsOf: file)).flatMap { try? JSONDecoder().decode(Value.self, from: $0) }
  }

  public static var report: Report? { read(reportFile) }

  /// 应用写下要打的内容并通知键盘；返回这次测试的 id
  public static func ask(for cases: [Case]) throws -> String {
    let request = Request(id: UUID().uuidString, created: Date(), cases: cases)
    try? FileManager.default.removeItem(at: folder)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    try JSONEncoder().encode(request).write(to: requestFile, options: .atomic)
    Signal.start.send()
    return request.id
  }

  // MARK: - 通知

  public enum Signal: String, CaseIterable {
    /// 应用：键盘在吗？ 键盘：在
    case ask, here
    case start, stop, progress

    private var name: CFString { "\(HamsterConstants.appGroupName).typingTest.\(rawValue)" as CFString }
    public var notification: Notification.Name { .init(name as String) }

    public func send() {
      CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(), .init(name), nil, nil, true)
    }

    /// 系统的通知转为本进程的通知
    static let forwarded: Void = {
      for signal in allCases {
        CFNotificationCenterAddObserver(
          CFNotificationCenterGetDarwinNotifyCenter(), nil,
          { _, _, name, _, _ in
            guard let name = name else { return }
            let text = name.rawValue as String
            DispatchQueue.main.async { NotificationCenter.default.post(name: .init(text), object: nil) }
          }, signal.name, nil, .deliverImmediately)
      }
    }()

    public func observe(_ action: @escaping () -> Void) -> NSObjectProtocol {
      _ = Self.forwarded
      return NotificationCenter.default.addObserver(forName: notification, object: nil, queue: .main) { _ in action() }
    }
  }
}

/// 键盘一侧：收到通知后自己打字。只打字母，最后清空，从不上屏，所以不会学到任何词
@MainActor
final class TypingTestRunner {
  private weak var controller: KeyboardInputViewController?
  private var observers: [NSObjectProtocol] = []
  private var running: Task<Void, Never>?

  init(controller: KeyboardInputViewController) { self.controller = controller }

  func listen() {
    guard observers.isEmpty else { return }
    observers = [
      TypingTest.Signal.ask.observe { TypingTest.Signal.here.send() },
      TypingTest.Signal.start.observe { [weak self] in Task { @MainActor in self?.start() } },
      TypingTest.Signal.stop.observe { [weak self] in Task { @MainActor in self?.running?.cancel() } },
    ]
    TypingTest.Signal.here.send()
  }

  func leave() {
    observers.forEach(NotificationCenter.default.removeObserver)
    observers = []
    running?.cancel()
  }

  private func start() {
    guard running == nil, let request: TypingTest.Request = TypingTest.read(TypingTest.requestFile),
          abs(request.created.timeIntervalSinceNow) < 10 else { return }
    running = Task { [weak self] in
      await self?.run(request)
      self?.running = nil
    }
  }

  private func run(_ request: TypingTest.Request) async {
    guard let rime = controller?.rimeContext else { return }
    let before = (rime.currentSchema, rime.latestSchema)
    pauseLog(for: 600)
    defer {
      KeyTimes.shared.onDrawn = nil
      if let schema = before.0 { rime.switchSchema(to: schema) }
      rime.latestSchema = before.1
      pauseLog(for: 0)
    }
    KeyTimes.shared.onDrawn = { _ in }
    // 键盘刚打开时 RIME 还在启动
    for _ in 0 ..< 100 where !Rime.shared.isRunning() { await pause(100) }
    var report = TypingTest.Report(id: request.id, cases: request.cases)
    save(report)
    for (number, test) in request.cases.enumerated() {
      if Task.isCancelled { break }
      let result = await type(test, picture: "\(number + 1).png")
      report.results.append(result)
      report.memory = min(report.memory, Int(os_proc_available_memory()) / 1_048_576)
      save(report)
    }
    report.finished = report.results.count == report.cases.count
    save(report)
  }

  private func type(_ test: TypingTest.Case, picture: String) async -> TypingTest.Result {
    var result = TypingTest.Result()
    guard let controller = controller else { return result }
    let rime = controller.rimeContext
    guard Rime.shared.isRunning() else {
      result.problem = "RIME 没有启动"
      return result
    }
    guard !controller.keyboardContext.keyboardType.isAlphabetic else {
      result.problem = "键盘在英文状态：请先切回中文"
      return result
    }
    if rime.currentSchema?.schemaId != test.schema {
      guard let schema = rime.switchableSchemas.first(where: { $0.schemaId == test.schema }) else {
        result.problem = "没有这个输入方案"
        return result
      }
      rime.switchSchema(to: schema)
      result.opened = true
      await pause(100)
    }
    rime.reset()
    await pause(20)
    for letter in test.keys {
      guard let key = await press(String(letter)) else {
        result.problem = "按键「\(letter)」没有反应"
        break
      }
      result.times.append(key.list)
    }
    await pause(30)
    // 次序以候选栏显示的为准：国语字会移到看得见的地方
    result.shown = (controller.view.flatMap({ bar(in: $0) })?.shown ?? rime.suggestions).prefix(10).map(\.text)
    if let view = controller.view, let data = photograph(view) {
      try? data.write(to: TypingTest.folder.appendingPathComponent(picture))
      result.picture = picture
    }
    rime.reset()
    await pause(20)
    return result
  }

  /// 与手指离开按键时相同的路径，到画面更新为止
  private func press(_ letter: String) async -> KeyTimes.Key? {
    await withCheckedContinuation { continuation in
      var waiting: CheckedContinuation<KeyTimes.Key?, Never>? = continuation
      func answer(_ key: KeyTimes.Key?) {
        waiting?.resume(returning: key)
        waiting = nil
      }
      KeyTimes.shared.onDrawn = { answer($0) }
      controller?.keyboardActionHandler.handle(.release, on: .character(letter))
      DispatchQueue.main.asyncAfter(deadline: .now() + 5) { answer(nil) }
    }
  }

  private func pause(_ milliseconds: UInt64) async { try? await Task.sleep(nanoseconds: milliseconds * 1_000_000) }

  private func bar(in view: UIView) -> CandidateWordsCollectionView? {
    view as? CandidateWordsCollectionView ?? view.subviews.lazy.compactMap { self.bar(in: $0) }.first
  }

  private func photograph(_ view: UIView) -> Data? {
    let format = UIGraphicsImageRendererFormat()
    format.scale = 2
    return UIGraphicsImageRenderer(bounds: view.bounds, format: format).pngData { context in
      UIColor.systemGray5.resolvedColor(with: view.traitCollection).setFill()
      context.fill(view.bounds)
      view.drawHierarchy(in: view.bounds, afterScreenUpdates: false)
    }
  }

  private func save(_ report: TypingTest.Report) {
    guard let data = try? JSONEncoder().encode(report) else { return }
    try? data.write(to: TypingTest.reportFile, options: .atomic)
    TypingTest.Signal.progress.send()
  }

  /// 测试期间不学习也不记录（lua/english_learned.lua）
  private func pauseLog(for seconds: Int) {
    let till = seconds > 0 ? Int(Date().timeIntervalSince1970) + seconds : 0
    try? "\(till)\n".write(
      to: FileManager.appGroupUserDataDirectoryURL.appendingPathComponent("english_typed.pause"), atomically: true, encoding: .utf8)
  }
}

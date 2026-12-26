//
//  TypingTestView.swift
//
//  「打字测试」页面，见 TypingTest.swift
//

import HamsterKeyboardKit
import HamsterKit
import SwiftUI
import UIKit

@MainActor
final class TypingTestModel: ObservableObject {
  /// 由网址 `hamster2line://app/typingTest?run` 打开时，键盘一出现就开始（电脑用它启动测试）
  static var runsAtOnce = false

  let plan = TypingTest.plan
  let names: [String: String]
  @Published var schema: String?
  @Published var onlyFaults = false
  @Published private(set) var keyboardIsHere = false
  @Published private(set) var isRunning = false
  @Published private(set) var results: [TypingTest.Case: TypingTest.Result] = [:]
  @Published private(set) var message = ""
  @Published private(set) var memory: Int?
  private(set) var asked: [TypingTest.Case] = []
  private var id = ""
  private var heardAt = Date.distantPast
  private var movedAt = Date()
  private var observers: [NSObjectProtocol] = []
  private var timer: Timer?

  init(names: [String: String]) {
    self.names = names
    if let last = TypingTest.report { take(last) }
  }

  var schemas: [String] {
    (plan?.cases ?? []).reduce(into: []) { all, test in if !all.contains(test.schema) { all.append(test.schema) } }
  }

  var chosen: [TypingTest.Case] { (plan?.cases ?? []).filter { schema == nil || $0.schema == schema } }

  func fault(of test: TypingTest.Case) -> String? {
    guard let plan = plan, let result = results[test] else { return nil }
    return result.fault(of: test, in: plan)
  }

  var listed: [TypingTest.Case] { chosen.filter { !onlyFaults || fault(of: $0) != nil } }

  func name(of schema: String) -> String { names[schema] ?? schema }

  /// 不能开始的原因
  var obstacle: String? {
    if plan == nil { return "没有测试内容：请先在 RIME 页面重新部署" }
    if !keyboardIsHere { return "请点一下输入框；如果不是仓双行，长按 🌐 选择它，并允许完全访问" }
    return nil
  }

  // MARK: - 与键盘往来

  func appear() {
    guard observers.isEmpty else { return }
    observers = [
      TypingTest.Signal.here.observe { [weak self] in Task { @MainActor in self?.heard() } },
      TypingTest.Signal.progress.observe { [weak self] in Task { @MainActor in self?.progress() } },
    ]
    timer = .scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in Task { @MainActor in self?.tick() } }
    TypingTest.Signal.ask.send()
  }

  func disappear() {
    observers.forEach(NotificationCenter.default.removeObserver)
    observers = []
    timer?.invalidate()
    if isRunning { stop() }
  }

  private func heard() {
    heardAt = Date()
    keyboardIsHere = true
    if Self.runsAtOnce {
      Self.runsAtOnce = false
      start()
    }
  }

  private func tick() {
    if isRunning {
      if Date().timeIntervalSince(movedAt) > 12 { end("键盘停止了，请重试") }
      return
    }
    TypingTest.Signal.ask.send()
    if Date().timeIntervalSince(heardAt) > 2.5 { keyboardIsHere = false }
  }

  func start() {
    guard !isRunning, obstacle == nil else { return }
    asked = chosen
    asked.forEach { results[$0] = nil }
    memory = nil
    do {
      id = try TypingTest.ask(for: asked)
      movedAt = Date()
      isRunning = true
      UIApplication.shared.isIdleTimerDisabled = true
      message = "正在打字…… 0 / \(asked.count)"
    } catch { message = "不能开始：\(error.localizedDescription)" }
  }

  func stop() {
    TypingTest.Signal.stop.send()
    end("已停止")
  }

  private func progress() {
    guard isRunning, let report = TypingTest.report, report.id == id else { return }
    movedAt = Date()
    take(report)
    message = "正在打字…… \(report.results.count) / \(report.cases.count)"
    if report.finished { end(summary) }
  }

  private func take(_ report: TypingTest.Report) {
    asked = report.cases
    for (test, result) in zip(report.cases, report.results) { results[test] = result }
    memory = report.memory == .max || report.memory == 0 ? nil : report.memory
    message = summary
  }

  private func end(_ text: String) {
    isRunning = false
    UIApplication.shared.isIdleTimerDisabled = false
    message = text
    heardAt = Date()
    copyForMac()
  }

  /// 电脑只能读取应用自己的目录
  private func copyForMac() {
    let place = FileManager.sandboxUserDataDirectory.deletingLastPathComponent().appendingPathComponent("TypingTest", isDirectory: true)
    try? FileManager.default.removeItem(at: place)
    try? FileManager.default.copyItem(at: TypingTest.folder, to: place)
  }

  // MARK: - 结果

  private var keys: [Int] { asked.compactMap { results[$0] }.flatMap { $0.times.map { $0[3] } }.sorted() }

  private var summary: String {
    let done = asked.filter { results[$0] != nil }
    guard !done.isEmpty else { return "" }
    let faults = done.filter { fault(of: $0) != nil }.count
    var parts = [faults == 0 ? "\(done.count) 项全部通过" : "\(done.count) 项中 \(faults) 项有问题"]
    if let worst = keys.last { parts.append("每键一般 \(keys[keys.count / 2]) 毫秒，最慢 \(worst)") }
    if let memory = memory { parts.append("剩余内存 \(memory) MB") }
    return parts.joined(separator: " · ")
  }

  var text: String {
    ([summary] + asked.compactMap { test in
      results[test].map { result in
        let fault = fault(of: test)
        return "\(fault == nil ? "✓" : "✗") \(name(of: test.schema)) \(test.keys) → \(result.shown.first ?? "—")"
          + " \(result.times.map { String($0[3]) }.joined(separator: " "))" + (fault.map { "（\($0)）" } ?? "")
      }
    }).joined(separator: "\n")
  }

  func picture(of test: TypingTest.Case) -> UIImage? {
    guard let name = results[test]?.picture, !name.isEmpty else { return nil }
    return UIImage(contentsOfFile: TypingTest.folder.appendingPathComponent(name).path)
  }
}

struct TypingTestView: View {
  @StateObject var model: TypingTestModel
  @State private var opened: TypingTest.Case?
  @State private var copied = false

  var body: some View {
    VStack(spacing: 0) {
      controls
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
      Divider()
      list
    }
    .background(Color(.systemGroupedBackground).ignoresSafeArea())
    .onAppear(perform: model.appear)
    .onDisappear(perform: model.disappear)
    .sheet(item: $opened) { TypingTestDetail(test: $0, model: model) }
  }

  private var controls: some View {
    VStack(alignment: .leading, spacing: 8) {
      HStack(spacing: 10) {
        OurKeyboardField(placeholder: "键盘在这里打字")
          .frame(height: 36)
        Button(action: model.isRunning ? model.stop : model.start) {
          Text(model.isRunning ? "停止" : "测试 \(model.chosen.count) 项")
            .font(.subheadline.weight(.semibold))
            .frame(minWidth: 76, minHeight: 36)
            .padding(.horizontal, 6)
            .foregroundColor(.white)
            .background(RoundedRectangle(cornerRadius: 8).fill(buttonColor))
        }
        .disabled(!model.isRunning && model.obstacle != nil)
      }
      HStack(spacing: 10) {
        Menu {
          Picker("输入方案", selection: $model.schema) {
            Text("全部方案").tag(String?.none)
            ForEach(model.schemas, id: \.self) { Text(model.name(of: $0)).tag(String?.some($0)) }
          }
        } label: {
          HStack(spacing: 4) {
            Text(model.schema.map(model.name) ?? "全部方案")
            Image(systemName: "chevron.up.chevron.down").font(.caption2)
          }
          .font(.subheadline)
        }
        .disabled(model.isRunning)
        Spacer()
        Picker("结果", selection: $model.onlyFaults) {
          Text("全部").tag(false)
          Text("有问题").tag(true)
        }
        .pickerStyle(.segmented)
        .frame(width: 140)
        Button {
          UIPasteboard.general.string = model.text
          copied = true
          DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { copied = false }
        } label: {
          Image(systemName: copied ? "checkmark" : "doc.on.doc").frame(width: 32, height: 32)
        }
        .disabled(model.results.isEmpty || model.isRunning)
        .accessibilityLabel("拷贝结果")
      }
      Text(status)
        .font(.footnote)
        .foregroundColor(.secondary)
        .fixedSize(horizontal: false, vertical: true)
    }
  }

  private var buttonColor: Color {
    model.isRunning ? .red : model.obstacle == nil ? .accentColor : Color(.systemGray3)
  }

  private var status: String {
    if !model.isRunning, let obstacle = model.obstacle { return obstacle }
    return model.message.isEmpty ? "键盘自己打字，不会上屏，也不会记住。时间从松开按键到画面更新" : model.message
  }

  private var list: some View {
    List {
      ForEach(model.schemas.filter { schema in model.listed.contains { $0.schema == schema } }, id: \.self) { schema in
        Section(header: Text(model.name(of: schema))) {
          ForEach(model.listed.filter { $0.schema == schema }, id: \.self) { test in
            Button { opened = test } label: { TypingTestRow(test: test, result: model.results[test], fault: model.fault(of: test)) }
              .disabled(model.results[test] == nil)
          }
        }
      }
      if model.listed.isEmpty {
        Text(model.onlyFaults ? "没有问题" : "没有测试内容").foregroundColor(.secondary)
      }
    }
    .listStyle(.insetGrouped)
  }
}

private struct TypingTestRow: View {
  let test: TypingTest.Case
  let result: TypingTest.Result?
  let fault: String?

  var body: some View {
    HStack(spacing: 10) {
      Image(systemName: result == nil ? "circle.dotted" : fault == nil ? "checkmark.circle.fill" : "xmark.circle.fill")
        .foregroundColor(result == nil ? .secondary : fault == nil ? .green : .red)
      VStack(alignment: .leading, spacing: 2) {
        Text(test.keys).font(.system(.subheadline, design: .monospaced)).foregroundColor(.primary)
        if let fault = fault { Text(fault).font(.caption).foregroundColor(.red) }
      }
      Spacer(minLength: 8)
      VStack(alignment: .trailing, spacing: 2) {
        Text(result.map { $0.shown.first ?? "—" } ?? test.expected)
          .font(.subheadline)
          .foregroundColor(result == nil ? .secondary : .primary)
          .lineLimit(1)
        if let slowest = result?.slowest { Text("最慢 \(slowest[3]) 毫秒").font(.caption).foregroundColor(.secondary) }
      }
    }
  }
}

extension TypingTest.Case: Identifiable {
  public var id: Self { self }
}

private struct TypingTestDetail: View {
  let test: TypingTest.Case
  let model: TypingTestModel
  @Environment(\.dismiss) private var dismiss

  var body: some View {
    NavigationView {
      List {
        if let picture = model.picture(of: test) {
          Image(uiImage: picture).resizable().scaledToFit().listRowInsets(EdgeInsets())
        }
        if let fault = model.fault(of: test) { Text(fault).foregroundColor(.red) }
        if let result = model.results[test] {
          Section(header: Text("候选")) { Text(result.shown.joined(separator: "　")) }
          Section(header: Text("每键的时间（毫秒）"), footer: Text("绘制：系统排版并更新画面")) {
            row("键", ["RIME", "候选栏", "绘制", "全部"]).font(.caption).foregroundColor(.secondary)
            ForEach(Array(zip(test.keys, result.times).enumerated()), id: \.offset) { _, one in
              let (key, time) = one
              row(String(key), [time[1], time[2], max(time[3] - time[0] - time[1] - time[2], 0), time[3]].map(String.init))
                .font(.system(.body, design: .monospaced))
            }
          }
        }
      }
      .navigationTitle(test.keys)
      .navigationBarTitleDisplayMode(.inline)
      .toolbar { ToolbarItem(placement: .confirmationAction) { Button("完成") { dismiss() } } }
    }
    .navigationViewStyle(.stack)
  }

  private func row(_ key: String, _ numbers: [String]) -> some View {
    HStack {
      Text(key).frame(width: 36, alignment: .leading)
      ForEach(Array(numbers.enumerated()), id: \.offset) { Text($0.element).frame(maxWidth: .infinity, alignment: .trailing) }
    }
  }
}

/// 打开时直接使用仓双行，不必按 🌐
private struct OurKeyboardField: UIViewRepresentable {
  let placeholder: String

  final class Field: UITextField {
    override var textInputContextIdentifier: String? { "typingTest" }
    override var textInputMode: UITextInputMode? {
      let ours = Bundle.main.bundleIdentifier ?? "-"
      return UITextInputMode.activeInputModes.first { mode in
        ((mode as NSObject).value(forKey: "identifier") as? String)?.hasPrefix(ours) == true
      } ?? super.textInputMode
    }
  }

  func makeUIView(context: Context) -> Field {
    let field = Field()
    field.placeholder = placeholder
    field.borderStyle = .roundedRect
    field.font = .preferredFont(forTextStyle: .subheadline)
    field.autocorrectionType = .no
    field.setContentHuggingPriority(.defaultLow, for: .horizontal)
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { field.becomeFirstResponder() }
    return field
  }

  func updateUIView(_ field: Field, context: Context) {}
}

final class TypingTestViewController: UIHostingController<TypingTestView> {
  init(names: [String: String]) {
    super.init(rootView: TypingTestView(model: TypingTestModel(names: names)))
    title = "打字测试"
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}

public extension HamsterAppDependencyContainer {
  /// 网址带 `?run`：打开后立即测试
  func openedTypingTest(with url: URL) {
    if url.query == "run" { Task { @MainActor in TypingTestModel.runsAtOnce = true } }
  }
}

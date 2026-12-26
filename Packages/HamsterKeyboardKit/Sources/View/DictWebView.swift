// The HTML designs of the dictionary in a web view, for the Mac's window and the phone's keyboard alike.
//
// Nothing comes from the net: the page and the font of rare characters are answered from memory under `dict://`, and any
// other address is refused. The text goes in as data (`DictPage.show`), never as HTML.

import WebKit

final class DictWebView: WKWebView {
  private let relay: DictWebRelay
  /// Its script runs once the page is there.
  private var waiting: String?
  private var isReady = false

  /// `font`: glyphs the system lacks. `said`: the page wants another word or design. `failed`: it cannot be shown.
  init(display: DictDisplay, font: URL? = nil, said: @escaping (DictDisplay.Message) -> Void, failed: @escaping () -> Void) {
    relay = DictWebRelay(html: display.html, font: font, said: said, failed: failed)
    let configuration = WKWebViewConfiguration()
    configuration.websiteDataStore = .nonPersistent()
    configuration.setURLSchemeHandler(relay, forURLScheme: DictDisplay.scheme)
    configuration.userContentController.add(relay, name: DictDisplay.handler)
    super.init(frame: CGRect(x: 0, y: 0, width: 400, height: 300), configuration: configuration)
    navigationDelegate = relay
    relay.loaded = { [weak self] in self?.ready() }
    if let address = URL(string: DictDisplay.address) { load(URLRequest(url: address)) }
  }

  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  func show(_ page: DictPage, design: String, picking: Bool = false, ownBar: Bool, then: (() -> Void)? = nil) {
    let script = DictDisplay.script(page, design: design, picking: picking, ownBar: ownBar)
    shown = then
    if isReady { run(script) } else { waiting = script }
  }

  /// How high the page is at this width; nil when it does not say.
  func measure(width: CGFloat, _ answer: @escaping (CGFloat?) -> Void) {
    evaluateJavaScript("DictPage.height(\(Int(width)))") { value, _ in
      answer((value as? NSNumber).map { CGFloat($0.doubleValue) })
    }
  }

  private var shown: (() -> Void)?

  private func ready() {
    isReady = true
    if let script = waiting { run(script) }
    waiting = nil
  }

  private func run(_ script: String) {
    evaluateJavaScript(script) { [weak self] _, error in
      if error != nil { self?.relay.failed() } else { self?.shown?() }
    }
  }

  #if os(macOS)
  /// The window is never the active one; without this its first click would only be noticed, not done.
  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
  #endif
}

/// Apart from the view, because the configuration keeps its handlers and would keep the view with them.
private final class DictWebRelay: NSObject, WKURLSchemeHandler, WKScriptMessageHandler, WKNavigationDelegate {
  let html: Data
  let font: URL?
  let said: (DictDisplay.Message) -> Void
  let failed: () -> Void
  var loaded: () -> Void = {}

  init(html: Data, font: URL?, said: @escaping (DictDisplay.Message) -> Void, failed: @escaping () -> Void) {
    (self.html, self.font, self.said, self.failed) = (html, font, said, failed)
  }

  func webView(_ webView: WKWebView, start task: WKURLSchemeTask) {
    guard let url = task.request.url else { return }
    let isFont = url.pathExtension == "otf"
    let data = isFont ? font.flatMap { try? Data(contentsOf: $0) } : url.lastPathComponent == "page.html" ? html : nil
    guard let data else { return task.didFailWithError(URLError(.fileDoesNotExist)) }
    let type = isFont ? "font/otf" : "text/html"
    task.didReceive(URLResponse(url: url, mimeType: type, expectedContentLength: data.count, textEncodingName: isFont ? nil : "utf-8"))
    task.didReceive(data)
    task.didFinish()
  }

  func webView(_ webView: WKWebView, stop task: WKURLSchemeTask) {}

  func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
    if let message = DictDisplay.Message(message.body) { said(message) }
  }

  // The form with a handler is written differently for Xcode 15 and 16; one that does not match is silently never called.
  func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction) async -> WKNavigationActionPolicy {
    action.request.url?.scheme == DictDisplay.scheme ? .allow : .cancel
  }

  func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) { loaded() }
  func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) { failed() }
  func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) { failed() }
  /// The system ends the page's process when memory is short, on the phone above all.
  func webViewWebContentProcessDidTerminate(_ webView: WKWebView) { failed() }
}

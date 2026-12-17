// A disposable test window for the general operator. It shows one local page in
// its own WKWebView and takes JSON-line commands on stdin. Clicks are real AppKit
// mouse events sent into this window. It never touches another app.
import AppKit
import WebKit

typealias Object = [String: Any]

func emit(_ packet: Object) {
    var data = (try? JSONSerialization.data(withJSONObject: packet)) ?? Data("{}".utf8)
    data.append(10)
    FileHandle.standardOutput.write(data)
}

let observeJS = """
(() => {
  const out = []; let n = 0;
  const sel = 'a,button,input,textarea,select,[role=button],[role=link],h1,h2,h3,li,td,th,p,label';
  for (const el of document.querySelectorAll(sel)) {
    const r = el.getBoundingClientRect();
    if (r.width < 1 || r.height < 1 || getComputedStyle(el).visibility === 'hidden') continue;
    const id = 'e' + (++n); el.dataset.rid = id;
    const tag = el.tagName.toLowerCase();
    const role = el.getAttribute('role') || ({a:'link',button:'button',input:'field',textarea:'field',select:'menu'}[tag] || 'text');
    const name = (el.getAttribute('aria-label') || el.innerText || el.placeholder || '').trim().slice(0, 160);
    const item = {id, role, name, x: Math.round(r.x + r.width/2), y: Math.round(r.y + r.height/2)};
    if ('value' in el && tag !== 'button' && tag !== 'li') item.value = el.value;
    if (document.activeElement === el) item.focused = true;
    if (role === 'text' && el.querySelector(sel)) continue;
    out.push(item);
  }
  return JSON.stringify({title: document.title, url: location.href, elements: out, human: window.__human || []});
})()
"""

final class Testbed: NSObject, NSApplicationDelegate, WKScriptMessageHandler, WKNavigationDelegate {
    var window: NSWindow!
    var web: WKWebView!
    var dropAfter = -1  // Test fault: clicks after this many are dropped.
    var clicks = 0
    var loading: ((Bool) -> Void)?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let config = WKWebViewConfiguration()
        config.userContentController.add(self, name: "human")
        web = WKWebView(frame: NSRect(x: 0, y: 0, width: 760, height: 520), configuration: config)
        web.navigationDelegate = self
        window = NSWindow(contentRect: NSRect(x: 40, y: 40, width: 760, height: 520),
                          styleMask: [.titled, .closable], backing: .buffered, defer: false)
        window.title = "Reach testbed (disposable)"
        window.contentView = web
        window.isReleasedWhenClosed = false
        // Show without activating, so the owner's front app keeps focus.
        window.orderFrontRegardless()
        emit(["event": "ready"])
        Thread.detachNewThread { [weak self] in
            while let line = readLine() {
                guard let json = try? JSONSerialization.jsonObject(with: Data(line.utf8)) as? Object else { continue }
                DispatchQueue.main.async { self?.handle(json) }
            }
            DispatchQueue.main.async { NSApp.terminate(nil) }
        }
    }

    func userContentController(_ c: WKUserContentController, didReceive message: WKScriptMessage) {
        emit(["event": "human_input", "detail": "\(message.body)"])
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) { loading?(true); loading = nil }

    func reply(_ id: Any?, _ body: Object) {
        var packet = body
        packet["reply"] = id ?? NSNull()
        emit(packet)
    }

    func handle(_ json: Object) {
        let id = json["id"]
        switch json["cmd"] as? String {
        case "load":
            let url = URL(fileURLWithPath: json["file"] as? String ?? "")
            loading = { [weak self] ok in self?.reply(id, ["ok": ok]) }
            web.loadFileURL(url, allowingReadAccessTo: url.deletingLastPathComponent())
        case "observe":
            web.evaluateJavaScript(observeJS) { [weak self] result, error in
                guard let self else { return }
                var body: Object = ["ok": error == nil]
                if let text = result as? String, let data = text.data(using: .utf8),
                   let page = try? JSONSerialization.jsonObject(with: data) as? Object { body.merge(page) { $1 } }
                guard let path = json["screenshot"] as? String else { return self.reply(id, body) }
                self.web.takeSnapshot(with: nil) { image, _ in
                    if let image, let tiff = image.tiffRepresentation, let rep = NSBitmapImageRep(data: tiff),
                       let png = rep.representation(using: .png, properties: [:]) {
                        try? png.write(to: URL(fileURLWithPath: path))
                        body["screenshot"] = path
                    }
                    self.reply(id, body)
                }
            }
        case "click":
            let x = json["x"] as? Double ?? 0, y = json["y"] as? Double ?? 0
            let seen = json["human_seen"] as? Int ?? 0
            clicks += 1
            if dropAfter >= 0 && clicks > dropAfter { return reply(id, ["ok": true, "hit": "dropped"]) }
            // Synthetic AppKit mouse events do not reach WebKit in a window that is not key,
            // and this window must never take focus from the owner. So the click is hit-tested
            // at the coordinates inside the page and dispatched as DOM pointer events.
            let js = """
            (() => { if ((window.__human || []).length > \(seen)) return 'human';
              window.__op = true; const el = document.elementFromPoint(\(x), \(y));
              if (!el) { window.__op = false; return 'nothing'; }
              for (const t of ['pointerdown','mousedown','pointerup','mouseup'])
                el.dispatchEvent(new MouseEvent(t, {bubbles: true, cancelable: true, clientX: \(x), clientY: \(y)}));
              const f = el.closest('input,textarea,select,button,a,[tabindex]'); if (f && f.focus) f.focus();
              el.click(); window.__op = false;
              return el.tagName.toLowerCase() + ':' + (el.innerText || el.placeholder || '').trim().slice(0, 60); })()
            """
            web.evaluateJavaScript(js) { [weak self] r, _ in self?.reply(id, ["ok": true, "hit": r as? String ?? "nothing"]) }
        case "type":
            let text = json["text"] as? String ?? ""
            let literal = String(data: try! JSONSerialization.data(withJSONObject: [text]), encoding: .utf8)!
            let seen = json["human_seen"] as? Int ?? 0
            web.evaluateJavaScript("if ((window.__human || []).length > \(seen)) { 'human' } else { window.__op = true; const ok = document.execCommand('insertText', false, \(literal)[0]); window.__op = false; ok }") { [weak self] r, e in
                if (r as? String) == "human" { return self?.reply(id, ["ok": false, "human": true]) ?? () }
                self?.reply(id, ["ok": (r as? Bool) ?? false, "error": e.map { "\($0)" } ?? NSNull()])
            }
        case "human_type":
            // Test harness only: simulate the person typing into a field.
            let sel = json["selector"] as? String ?? "textarea"
            let text = String(data: try! JSONSerialization.data(withJSONObject: [json["text"] as? String ?? ""]), encoding: .utf8)!
            web.evaluateJavaScript("(() => { const el = document.querySelector('\(sel)'); el.focus(); el.value = \(text)[0]; el.dispatchEvent(new Event('input', {bubbles: true})); return true })()") { [weak self] _, _ in
                self?.reply(id, ["ok": true])
            }
        case "probe":
            // Test harness only: read ground truth from the page, independent of the operator.
            web.evaluateJavaScript("JSON.stringify(\(json["expr"] as? String ?? "null"))") { [weak self] r, _ in
                self?.reply(id, ["ok": true, "value": r as? String ?? "null"])
            }
        case "drop_clicks":
            dropAfter = json["after"] as? Int ?? -1
            reply(id, ["ok": true])
        case "quit":
            reply(id, ["ok": true])
            window.close()
            NSApp.terminate(nil)
        default:
            reply(id, ["ok": false, "error": "unknown command"])
        }
    }
}

@main
struct Main {
    @MainActor static func main() {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        let delegate = Testbed()
        app.delegate = delegate
        withExtendedLifetime(delegate) { app.run() }
    }
}

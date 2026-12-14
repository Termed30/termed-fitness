import SwiftUI
import WebKit
import EventKit

// Termed Fitness as an iPhone app: a native shell around the web app, which is
// bundled inside the app (folder "web") and served through a custom URL scheme.
// That keeps it working offline and gives IndexedDB, camera and file pickers.

@main
struct TermedFitnessApp: App {
    @StateObject private var model = WebModel()

    var body: some Scene {
        WindowGroup {
            WebContainer(webView: model.webView)
                .ignoresSafeArea()
                .background(Color("LaunchBackground"))
                .onOpenURL { model.open($0) }
        }
    }
}

struct WebContainer: UIViewRepresentable {
    let webView: WKWebView
    func makeUIView(context: Context) -> WKWebView { webView }
    func updateUIView(_ uiView: WKWebView, context: Context) {}
}

final class WebModel: NSObject, ObservableObject {
    static let scheme = "termedfitness"
    let webView: WKWebView
    private var downloads: [ObjectIdentifier: URL] = [:]
    private let eventStore = EKEventStore()

    override init() {
        let config = WKWebViewConfiguration()
        config.setURLSchemeHandler(BundleSchemeHandler(), forURLScheme: Self.scheme)
        config.allowsInlineMediaPlayback = true
        config.mediaTypesRequiringUserActionForPlayback = []
        config.websiteDataStore = .default()
        let contentController = WKUserContentController()
        config.userContentController = contentController

        webView = WKWebView(frame: .zero, configuration: config)
        super.init()

        contentController.add(self, name: "termed")
        #if DEBUG
        // Forwards page errors to the Xcode console
        contentController.addUserScript(WKUserScript(source: """
            window.addEventListener('error', e => webkit.messageHandlers.termed.postMessage({log: 'JS error: ' + e.message + ' @ ' + (e.filename || '') + ':' + (e.lineno || 0)}));
            window.addEventListener('unhandledrejection', e => webkit.messageHandlers.termed.postMessage({log: 'Promise: ' + (e.reason && (e.reason.stack || e.reason.message) || e.reason)}));
            """, injectionTime: .atDocumentStart, forMainFrameOnly: true))
        #endif
        webView.navigationDelegate = self
        webView.uiDelegate = self
        webView.scrollView.contentInsetAdjustmentBehavior = .never
        webView.allowsBackForwardNavigationGestures = false
        webView.isOpaque = false
        webView.backgroundColor = UIColor(named: "LaunchBackground")
        webView.scrollView.backgroundColor = UIColor(named: "LaunchBackground")
        #if DEBUG
        if #available(iOS 16.4, *) { webView.isInspectable = true }
        #endif
        webView.load(URLRequest(url: URL(string: "\(Self.scheme)://app/index.html")!))
    }

    /// Links from outside, e.g. the Health shortcut:
    /// termedfitness://app/index.html#/sync?sleep=7,5 or termedfitness://sync?sleep=7,5
    func open(_ url: URL) {
        guard url.scheme == Self.scheme else { return }
        #if DEBUG
        // Simulator testing: termedfitness://dev imports the PDFs from _private
        if url.host == "dev" {
            webView.evaluateJavaScript("import('./js/importer.js').then(m => m.devImport()).then(() => location.reload())")
            return
        }
        #endif
        var hash: String?
        if let fragment = url.fragment, !fragment.isEmpty {
            hash = "#" + fragment
        } else if let host = url.host, host != "app" {
            hash = "#/\(host)" + (url.query.map { "?" + $0 } ?? "")
        }
        guard let hash else { return }
        if webView.isLoading || webView.url == nil {
            webView.load(URLRequest(url: URL(string: "\(Self.scheme)://app/index.html\(hash)")!))
            return
        }
        guard let data = try? JSONSerialization.data(withJSONObject: [hash]),
              let json = String(data: data, encoding: .utf8) else { return }
        webView.evaluateJavaScript("location.hash = \(json)[0]")
    }

    private func topController() -> UIViewController? {
        let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
        var top = scene?.windows.first(where: { $0.isKeyWindow })?.rootViewController
        while let presented = top?.presentedViewController { top = presented }
        return top
    }

    fileprivate func share(_ url: URL) {
        let sheet = UIActivityViewController(activityItems: [url], applicationActivities: nil)
        sheet.popoverPresentationController?.sourceView = webView
        topController()?.present(sheet, animated: true)
    }
}

// MARK: - Bridge for things a web page cannot do on iOS

extension WebModel: WKScriptMessageHandler {
    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        guard let body = message.body as? [String: Any] else { return }
        if let log = body["log"] as? String { NSLog("[web] %@", log) }
        if let keep = body["keepAwake"] as? Bool {
            UIApplication.shared.isIdleTimerDisabled = keep
        }
        if let events = body["calendar"] as? [[String: Any]] {
            addToCalendar(events)
        }
        if let kind = body["haptic"] as? String {
            switch kind {
            case "success": UINotificationFeedbackGenerator().notificationOccurred(.success)
            case "warning": UINotificationFeedbackGenerator().notificationOccurred(.warning)
            default: UIImpactFeedbackGenerator(style: .medium).impactOccurred()
            }
        }
    }
}

// MARK: - Calendar reminders

extension WebModel {
    /// Adds repeating reminders (weekly per weekday, daily for creatine and check-in)
    func addToCalendar(_ events: [[String: Any]]) {
        eventStore.requestWriteOnlyAccessToEvents { granted, _ in
            DispatchQueue.main.async {
                guard granted, let calendar = self.eventStore.defaultCalendarForNewEvents else {
                    self.alert("Kein Zugriff auf den Kalender",
                               "Erlaube ihn unter Einstellungen > Apps > Termed Fitness > Kalender.")
                    return
                }
                let parse = DateFormatter()
                parse.locale = Locale(identifier: "en_US_POSIX")
                parse.dateFormat = "yyyyMMdd'T'HHmmss"
                var added = 0
                for item in events {
                    guard let title = item["title"] as? String,
                          let startText = item["start"] as? String, let start = parse.date(from: startText) else { continue }
                    let event = EKEvent(eventStore: self.eventStore)
                    event.calendar = calendar
                    event.title = title
                    event.notes = item["notes"] as? String
                    event.startDate = start
                    event.endDate = start.addingTimeInterval(15 * 60)
                    event.addAlarm(EKAlarm(relativeOffset: 0))
                    let end = (item["until"] as? String).flatMap { parse.date(from: $0) }
                    let frequency: EKRecurrenceFrequency = (item["rule"] as? String) == "daily" ? .daily : .weekly
                    event.addRecurrenceRule(EKRecurrenceRule(recurrenceWith: frequency, interval: 1,
                                                             end: end.map { EKRecurrenceEnd(end: $0) }))
                    if (try? self.eventStore.save(event, span: .futureEvents, commit: false)) != nil { added += 1 }
                }
                do {
                    try self.eventStore.commit()
                    self.alert("Im Kalender eingetragen", "\(added) Erinnerungen bis zum Saisonstart. Du bekommst sie als Mitteilung, auch wenn die App zu ist.")
                } catch {
                    self.alert("Eintragen hat nicht geklappt", error.localizedDescription)
                }
            }
        }
    }

    func alert(_ title: String, _ message: String) {
        let alert = UIAlertController(title: title, message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "OK", style: .default))
        topController()?.present(alert, animated: true)
    }
}

// MARK: - Navigation, links and downloads

extension WebModel: WKNavigationDelegate, WKUIDelegate, WKDownloadDelegate {
    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction,
                 decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        if action.shouldPerformDownload { decisionHandler(.download); return }
        guard let url = action.request.url, let scheme = url.scheme else { decisionHandler(.allow); return }
        if [Self.scheme, "about", "blob", "data"].contains(scheme) { decisionHandler(.allow); return }
        // Video players (Vimeo, YouTube) load inside the page
        if action.targetFrame != nil, action.targetFrame?.isMainFrame == false { decisionHandler(.allow); return }
        // Everything else opens outside the app (Safari, Vimeo app, Calendar)
        UIApplication.shared.open(url)
        decisionHandler(.cancel)
    }

    #if DEBUG
    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        // Logs how long the first screen takes to appear
        webView.evaluateJavaScript("""
            (() => { const t = setInterval(() => {
              if (document.querySelector('.tab, .setup, h1')) { clearInterval(t);
                webkit.messageHandlers.termed.postMessage({log: 'first screen after ' + Math.round(performance.now()) + ' ms'}); }
            }, 20); })()
            """)
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        NSLog("[web] load failed %@", String(describing: error))
    }
    #endif

    /// iOS may end the web process in the background; without this the app stays blank
    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        if webView.url != nil { webView.reload() }
        else { webView.load(URLRequest(url: URL(string: "\(Self.scheme)://app/index.html")!)) }
    }

    func webView(_ webView: WKWebView, navigationAction: WKNavigationAction, didBecome download: WKDownload) {
        download.delegate = self
    }

    func webView(_ webView: WKWebView, navigationResponse: WKNavigationResponse, didBecome download: WKDownload) {
        download.delegate = self
    }

    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
                 for action: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        if let url = action.request.url { UIApplication.shared.open(url) }
        return nil
    }

    func download(_ download: WKDownload, decideDestinationUsing response: URLResponse,
                  suggestedFilename: String, completionHandler: @escaping (URL?) -> Void) {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("exports")
        try? FileManager.default.removeItem(at: folder) // keep only the latest export
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appendingPathComponent((suggestedFilename as NSString).lastPathComponent)
        downloads[ObjectIdentifier(download)] = url
        completionHandler(url)
    }

    func downloadDidFinish(_ download: WKDownload) {
        guard let url = downloads.removeValue(forKey: ObjectIdentifier(download)) else { return }
        share(url)
    }

    func download(_ download: WKDownload, didFailWithError error: Error, resumeData: Data?) {
        downloads.removeValue(forKey: ObjectIdentifier(download))
        alert("Speichern hat nicht geklappt", "Bitte nochmal versuchen. Ist das iPhone fast voll?")
    }

    func webView(_ webView: WKWebView, runJavaScriptAlertPanelWithMessage message: String,
                 initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping () -> Void) {
        let alert = UIAlertController(title: nil, message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "OK", style: .default) { _ in completionHandler() })
        guard let top = topController(), !top.isBeingPresented, !top.isBeingDismissed else { completionHandler(); return }
        top.present(alert, animated: true)
    }

    func webView(_ webView: WKWebView, runJavaScriptConfirmPanelWithMessage message: String,
                 initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping (Bool) -> Void) {
        let alert = UIAlertController(title: nil, message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "Abbrechen", style: .cancel) { _ in completionHandler(false) })
        alert.addAction(UIAlertAction(title: "OK", style: .default) { _ in completionHandler(true) })
        guard let top = topController(), !top.isBeingPresented, !top.isBeingDismissed else { completionHandler(false); return }
        top.present(alert, animated: true)
    }
}

// MARK: - Serves the bundled web app from the folder "web"

final class BundleSchemeHandler: NSObject, WKURLSchemeHandler {
    private let root = Bundle.main.resourceURL!.appendingPathComponent("web").standardizedFileURL

    func webView(_ webView: WKWebView, start task: WKURLSchemeTask) {
        guard let url = task.request.url else { return }
        var path = url.path
        if path.isEmpty || path == "/" { path = "/index.html" }
        var base = root
        #if DEBUG && targetEnvironment(simulator)
        // The simulator may read the private test PDFs straight from the project folder
        if path.hasPrefix("/_private/") {
            base = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
                .appendingPathComponent("../../_private").standardizedFileURL
            path = String(path.dropFirst("/_private".count))
        }
        #endif
        let file = base.appendingPathComponent(String(path.dropFirst())).standardizedFileURL

        guard file.path.hasPrefix(base.path + "/"), let data = try? Data(contentsOf: file) else {
            let response = HTTPURLResponse(url: url, statusCode: 404, httpVersion: "HTTP/1.1",
                                           headerFields: ["Content-Type": "text/plain"])!
            task.didReceive(response)
            task.didReceive(Data())
            task.didFinish()
            return
        }
        let response = HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: [
            "Content-Type": Self.mime(file.pathExtension),
            "Content-Length": String(data.count),
            "Cache-Control": "no-cache",
            "Access-Control-Allow-Origin": "*",
        ])!
        task.didReceive(response)
        task.didReceive(data)
        task.didFinish()
    }

    func webView(_ webView: WKWebView, stop task: WKURLSchemeTask) {}

    static func mime(_ ext: String) -> String {
        switch ext.lowercased() {
        case "html": return "text/html; charset=utf-8"
        case "js", "mjs": return "text/javascript; charset=utf-8"
        case "css": return "text/css; charset=utf-8"
        case "json", "webmanifest": return "application/json"
        case "png": return "image/png"
        case "jpg", "jpeg": return "image/jpeg"
        case "svg": return "image/svg+xml"
        case "woff2": return "font/woff2"
        default: return "application/octet-stream"
        }
    }
}

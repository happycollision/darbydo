import SwiftUI
import UIKit
import WebKit

/// The custom URL scheme the bundled web build is served from.
/// Change this one constant to switch schemes.
let appURLScheme = "darbydo"

/// The page loaded at launch.
let appStartURL = URL(string: "\(appURLScheme)://app/index.html")!

/// Full-screen WKWebView that runs the bundled web game.
struct GameWebView: UIViewRepresentable {
    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeUIView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.allowsInlineMediaPlayback = true
        configuration.mediaTypesRequiringUserActionForPlayback = []
        configuration.setURLSchemeHandler(context.coordinator.schemeHandler, forURLScheme: appURLScheme)

        let script = WKUserScript(
            source: GameWebView.userScriptSource,
            injectionTime: .atDocumentStart,
            forMainFrameOnly: true
        )
        configuration.userContentController.addUserScript(script)

        let webView = WKWebView(frame: .zero, configuration: configuration)
        webView.navigationDelegate = context.coordinator
        webView.isOpaque = false
        webView.backgroundColor = .black
        webView.allowsLinkPreview = false
        webView.allowsBackForwardNavigationGestures = false

        let scrollView = webView.scrollView
        scrollView.backgroundColor = .black
        scrollView.isScrollEnabled = false
        scrollView.bounces = false
        scrollView.alwaysBounceVertical = false
        scrollView.alwaysBounceHorizontal = false
        scrollView.minimumZoomScale = 1.0
        scrollView.maximumZoomScale = 1.0
        scrollView.bouncesZoom = false
        scrollView.pinchGestureRecognizer?.isEnabled = false
        scrollView.contentInsetAdjustmentBehavior = .never
        scrollView.showsVerticalScrollIndicator = false
        scrollView.showsHorizontalScrollIndicator = false

        #if DEBUG
        webView.isInspectable = true
        #endif

        webView.load(URLRequest(url: appStartURL))
        return webView
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {
    }

    /// Disables callouts, text selection and zoom gestures in the page.
    static let userScriptSource = """
    (function () {
      var style = document.createElement('style');
      style.textContent = '* { -webkit-touch-callout: none; -webkit-user-select: none; user-select: none; } html, body { touch-action: manipulation; }';
      document.documentElement.appendChild(style);
      var stop = function (event) { event.preventDefault(); };
      document.addEventListener('gesturestart', stop, { passive: false });
      document.addEventListener('gesturechange', stop, { passive: false });
      document.addEventListener('gestureend', stop, { passive: false });
      document.addEventListener('dblclick', stop, { passive: false });
    })();
    """

    final class Coordinator: NSObject, WKNavigationDelegate {
        let schemeHandler = BundleSchemeHandler()

        func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
            // The web content process was killed (memory pressure, crash).
            // Start the game again instead of leaving a blank screen.
            if webView.url != nil {
                webView.reload()
            } else {
                webView.load(URLRequest(url: appStartURL))
            }
        }
    }
}

/// Serves files from `Bundle.main.resourceURL/web/` for `appURLScheme` URLs.
final class BundleSchemeHandler: NSObject, WKURLSchemeHandler {
    private var activeTasks = Set<ObjectIdentifier>()

    private let webRoot: URL = {
        let resources = Bundle.main.resourceURL ?? Bundle.main.bundleURL
        return resources.appendingPathComponent("web", isDirectory: true).standardizedFileURL
    }()

    func webView(_ webView: WKWebView, start urlSchemeTask: WKURLSchemeTask) {
        let taskID = ObjectIdentifier(urlSchemeTask)
        activeTasks.insert(taskID)
        defer { activeTasks.remove(taskID) }

        guard let requestURL = urlSchemeTask.request.url else {
            respond(to: urlSchemeTask, taskID: taskID, url: appStartURL, status: 404, data: Data(), mimeType: "text/plain")
            return
        }

        guard let fileURL = resolveFileURL(for: requestURL),
              let data = try? Data(contentsOf: fileURL) else {
            respond(to: urlSchemeTask, taskID: taskID, url: requestURL, status: 404, data: Data(), mimeType: "text/plain")
            return
        }

        respond(
            to: urlSchemeTask,
            taskID: taskID,
            url: requestURL,
            status: 200,
            data: data,
            mimeType: BundleSchemeHandler.mimeType(forExtension: fileURL.pathExtension)
        )
    }

    func webView(_ webView: WKWebView, stop urlSchemeTask: WKURLSchemeTask) {
        activeTasks.remove(ObjectIdentifier(urlSchemeTask))
    }

    /// Maps a request URL to a file inside `webRoot`, or nil if the path
    /// escapes it or the file does not exist.
    private func resolveFileURL(for requestURL: URL) -> URL? {
        var path = requestURL.path(percentEncoded: false)
        while path.hasPrefix("/") {
            path.removeFirst()
        }
        if path.isEmpty || path.hasSuffix("/") {
            path += "index.html"
        }

        let candidate = webRoot.appendingPathComponent(path, isDirectory: false).standardizedFileURL
        let rootPath = webRoot.path.hasSuffix("/") ? webRoot.path : webRoot.path + "/"
        guard candidate.path.hasPrefix(rootPath) else {
            return nil
        }

        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: candidate.path, isDirectory: &isDirectory),
              !isDirectory.boolValue else {
            return nil
        }
        return candidate
    }

    private func respond(
        to urlSchemeTask: WKURLSchemeTask,
        taskID: ObjectIdentifier,
        url: URL,
        status: Int,
        data: Data,
        mimeType: String
    ) {
        // Never call back into a task WebKit has already stopped.
        guard activeTasks.contains(taskID) else {
            return
        }

        let headers: [String: String] = [
            "Content-Type": mimeType,
            "Content-Length": String(data.count),
            "Cache-Control": "no-cache",
            "Access-Control-Allow-Origin": "*",
        ]
        guard let response = HTTPURLResponse(
            url: url,
            statusCode: status,
            httpVersion: "HTTP/1.1",
            headerFields: headers
        ) else {
            urlSchemeTask.didFailWithError(URLError(.badServerResponse))
            return
        }

        urlSchemeTask.didReceive(response)
        if !data.isEmpty {
            urlSchemeTask.didReceive(data)
        }
        urlSchemeTask.didFinish()
    }

    private static func mimeType(forExtension pathExtension: String) -> String {
        switch pathExtension.lowercased() {
        case "html", "htm":
            return "text/html; charset=utf-8"
        case "js", "mjs":
            return "text/javascript; charset=utf-8"
        case "css":
            return "text/css; charset=utf-8"
        case "json":
            return "application/json"
        case "png":
            return "image/png"
        case "jpg", "jpeg":
            return "image/jpeg"
        case "svg":
            return "image/svg+xml"
        case "wasm":
            return "application/wasm"
        default:
            // Includes .xm tracker modules.
            return "application/octet-stream"
        }
    }
}

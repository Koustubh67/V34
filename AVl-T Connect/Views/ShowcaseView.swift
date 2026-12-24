import SwiftUI
import UIKit
import WebKit

/// The company page between the splash and the app (see `LaunchGateModel`), full screen: the site
/// runs to the top edge (`RootView` hides the status bar while it shows), with a bar at the bottom
/// for Back / Forward / Home / Reload.
struct ShowcaseView: View {
    let model: ShowcaseBrowserModel
    let onContinue: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            ZStack(alignment: .bottom) {
                // The site's own background fills the top edge; its text starts below the
                // Dynamic Island / camera housing (WebKit keeps it inside the safe area).
                ShowcaseWebView(model: model)
                if !model.hasContent {
                    cover
                        .transition(.opacity)
                }
                if let problem = model.loadProblem {
                    problemBanner(problem)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .ignoresSafeArea(edges: .top)
            .animation(.easeOut(duration: 0.25), value: model.hasContent)
            .animation(.snappy, value: model.loadProblem)
            controlBar
        }
        .background(Theme.canvas.ignoresSafeArea())
        // Keeps the bar usable at the largest text sizes.
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
    }

    // MARK: Bar

    /// Thin accent line along the top of the bottom bar while a page loads.
    private var progressLine: some View {
        GeometryReader { proxy in
            Capsule()
                .fill(Color.accentColor)
                .frame(width: proxy.size.width * max(0.06, model.progress), height: 2)
                .animation(.easeOut(duration: 0.2), value: model.progress)
        }
        .frame(height: 2)
        .opacity(model.isLoading && model.hasContent ? 1 : 0)
        .animation(.easeInOut(duration: 0.3), value: model.isLoading)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private var controlBar: some View {
        HStack(spacing: 0) {
            iconButton("chevron.backward", label: "Back", id: "showcase.back", enabled: model.canGoBack) {
                model.run(.back)
            }
            .frame(maxWidth: .infinity)

            iconButton("chevron.forward", label: "Forward", id: "showcase.forward", enabled: model.canGoForward) {
                model.run(.forward)
            }
            .frame(maxWidth: .infinity)

            iconButton("house", label: "Home", id: "showcase.home") {
                model.run(.home)
            }
            .frame(maxWidth: .infinity)

            iconButton(model.isLoading ? "xmark" : "arrow.clockwise",
                       label: model.isLoading ? "Stop" : "Reload",
                       id: "showcase.control.reload",
                       enabled: model.hasContent) {
                model.run(model.isLoading ? .stop : .reload)
            }
            .frame(maxWidth: .infinity)

            // Commented out Continue button while showcase navigation is standalone.
            // Spacer(minLength: 12)
            // Button(action: onContinue) {
            //     HStack(spacing: 6) {
            //         Text("Continue")
            //         Image(systemName: "arrow.right")
            //             .font(.subheadline.weight(.bold))
            //     }
            // }
            // .buttonStyle(PrimaryButtonStyle(fullWidth: false))
            // .accessibilityHint("Opens AVl-T Connect")
            // .accessibilityIdentifier("showcase.continue")
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(.bar)
        .overlay(alignment: .top) {
            Rectangle().fill(Theme.hairline).frame(height: 0.5)
        }
        .overlay(alignment: .topLeading) { progressLine }
    }

    private func iconButton(_ symbol: String, label: LocalizedStringKey, id: String, enabled: Bool = true,
                            action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 19, weight: .semibold))
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .disabled(!enabled)
        .accessibilityLabel(label)
        .accessibilityIdentifier(id)
    }

    // MARK: Page states

    /// Until something from the site is on screen (no blank white page).
    private var cover: some View {
        VStack(spacing: 16) {
            if model.isLoading {
                ProgressView()
                    .controlSize(.large)
                Text("Opening \(model.host)…")
                    .font(.subheadline)
                    .foregroundStyle(Theme.textSecondary)
            } else {
                Image(systemName: "wifi.exclamationmark")
                    .font(.system(size: 34, weight: .semibold))
                    .foregroundStyle(Theme.textSecondary)
                Text("This page didn't open")
                    .font(.headline)
                Button("Try Again") { model.run(.home) }
                    .buttonStyle(SecondaryButtonStyle())
            }
        }
        .multilineTextAlignment(.center)
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.canvas)
    }

    /// A later page didn't load; the one on screen stays.
    private func problemBanner(_ message: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(Theme.warning)
            Text(message)
                .font(.footnote)
                .lineLimit(2)
                .frame(maxWidth: .infinity, alignment: .leading)
            Button("Retry") { model.retry() }
                .buttonStyle(SecondaryButtonStyle(compact: true))
        }
        .padding(12)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .padding(12)
    }
}

// MARK: - Web view

private struct ShowcaseWebView: UIViewRepresentable {
    let model: ShowcaseBrowserModel

    func makeCoordinator() -> ShowcaseBridge {
        ShowcaseBridge(model: model)
    }

    func makeUIView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.allowsInlineMediaPlayback = true
        let webView = WKWebView(frame: .zero, configuration: configuration)
        webView.allowsBackForwardNavigationGestures = true
        #if DEBUG
        webView.isInspectable = true // Safari ▸ Develop, to debug the page
        #endif
        context.coordinator.attach(to: webView)
        return webView
    }

    func updateUIView(_ webView: WKWebView, context: Context) {}

    static func dismantleUIView(_ webView: WKWebView, coordinator: ShowcaseBridge) {
        coordinator.detach(from: webView)
    }
}

/// Connects the web view and the model: reports what happens, runs the bars' commands, and
/// applies the model's rules to every link and answer.
@MainActor
private final class ShowcaseBridge: NSObject, WKNavigationDelegate, WKUIDelegate {
    private let model: ShowcaseBrowserModel
    private var watchers: [NSKeyValueObservation] = []
    private let refresher = UIRefreshControl()

    init(model: ShowcaseBrowserModel) {
        self.model = model
    }

    func attach(to webView: WKWebView) {
        webView.navigationDelegate = self
        webView.uiDelegate = self

        refresher.addTarget(self, action: #selector(pulledToRefresh), for: .valueChanged)
        webView.scrollView.refreshControl = refresher

        // Single-page sites change the title and Back / Forward without a navigation.
        watchers = [
            watch(webView, \.title), watch(webView, \.url),
            watch(webView, \.canGoBack), watch(webView, \.canGoForward),
            watch(webView, \.isLoading), watch(webView, \.estimatedProgress),
        ]

        let start = model.link.start
        model.perform = { [weak webView] command in
            guard let webView else { return }
            switch command {
            case .back: webView.goBack()
            case .forward: webView.goForward()
            case .home: webView.load(Self.request(start))
            case .stop: webView.stopLoading()
            case .open(let url): webView.load(Self.request(url))
            case .reload:
                if webView.url == nil {
                    webView.load(Self.request(start))
                } else {
                    webView.reload()
                }
            }
        }

        webView.load(Self.request(start))
        report(webView)
    }

    func detach(from webView: WKWebView) {
        watchers.forEach { $0.invalidate() }
        watchers = []
        model.perform = nil
        webView.stopLoading()
        webView.navigationDelegate = nil
        webView.uiDelegate = nil
    }

    /// A site that doesn't answer gives up after 20 seconds (then the app opens instead).
    private static func request(_ url: URL) -> URLRequest {
        URLRequest(url: url, cachePolicy: .useProtocolCachePolicy, timeoutInterval: 20)
    }

    /// WebKit changes these properties on the main thread.
    private func watch<Value>(_ webView: WKWebView, _ keyPath: KeyPath<WKWebView, Value>) -> NSKeyValueObservation {
        webView.observe(keyPath) { [weak self] webView, _ in
            MainActor.assumeIsolated { self?.report(webView) }
        }
    }

    private func report(_ webView: WKWebView) {
        model.update(title: webView.title, url: webView.url,
                     canGoBack: webView.canGoBack, canGoForward: webView.canGoForward,
                     isLoading: webView.isLoading, progress: webView.estimatedProgress)
        if !webView.isLoading, refresher.isRefreshing { refresher.endRefreshing() }
    }

    @objc private func pulledToRefresh() {
        model.run(.reload)
    }

    // MARK: Where links go

    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction,
                 decisionHandler: @escaping @MainActor (WKNavigationActionPolicy) -> Void) {
        guard let url = navigationAction.request.url else { return decisionHandler(.cancel) }
        // No target frame: a link meant for a new window, which opens in this page instead.
        let mainFrame = navigationAction.targetFrame?.isMainFrame ?? true
        let tapped = navigationAction.navigationType == .linkActivated
        switch model.route(for: url, mainFrame: mainFrame, tapped: tapped) {
        case .open:
            decisionHandler(.allow)
        case .handOff:
            UIApplication.shared.open(url)
            decisionHandler(.cancel)
        case .drop:
            decisionHandler(.cancel)
        }
    }

    func webView(_ webView: WKWebView, decidePolicyFor navigationResponse: WKNavigationResponse,
                 decisionHandler: @escaping @MainActor (WKNavigationResponsePolicy) -> Void) {
        guard navigationResponse.isForMainFrame else { return decisionHandler(.allow) }
        guard navigationResponse.canShowMIMEType else {
            // A file the page can't show (a download): Safari can, once the site is on screen.
            if model.hasContent, let url = navigationResponse.response.url { UIApplication.shared.open(url) }
            return decisionHandler(.cancel)
        }
        let status = (navigationResponse.response as? HTTPURLResponse)?.statusCode ?? 200
        decisionHandler(model.shouldShow(status: status) ? .allow : .cancel)
    }

    /// `target="_blank"` and `window.open`: the request has already been checked above, so it
    /// loads in this page.
    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
                 for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        if navigationAction.targetFrame == nil { webView.load(navigationAction.request) }
        return nil
    }

    // MARK: Loading

    func webView(_ webView: WKWebView, didCommit navigation: WKNavigation!) {
        model.pageCommitted()
        report(webView)
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        model.pageFinished()
        report(webView)
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        model.pageFailed(error)
        report(webView)
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        model.pageFailed(error)
        report(webView)
    }

    /// The page's process was stopped (for example to free memory): load it again, not a blank page.
    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        model.run(.reload)
    }

    // MARK: The page's own alerts (a contact form's "Thank you!")

    func webView(_ webView: WKWebView, runJavaScriptAlertPanelWithMessage message: String,
                 initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping @MainActor () -> Void) {
        guard let presenter = presenter(for: webView) else { return completionHandler() }
        let alert = UIAlertController(title: webView.url?.host(), message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: String(localized: "OK"), style: .default) { _ in completionHandler() })
        presenter.present(alert, animated: true)
    }

    func webView(_ webView: WKWebView, runJavaScriptConfirmPanelWithMessage message: String,
                 initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping @MainActor (Bool) -> Void) {
        guard let presenter = presenter(for: webView) else { return completionHandler(false) }
        let alert = UIAlertController(title: webView.url?.host(), message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: String(localized: "Cancel"), style: .cancel) { _ in completionHandler(false) })
        alert.addAction(UIAlertAction(title: String(localized: "OK"), style: .default) { _ in completionHandler(true) })
        presenter.present(alert, animated: true)
    }

    /// The screen's top view controller, to present an alert from.
    private func presenter(for view: UIView) -> UIViewController? {
        var top = view.window?.rootViewController
        while let next = top?.presentedViewController { top = next }
        return top
    }
}

#if DEBUG
#Preview("Company page") {
    ShowcaseView(model: ShowcaseBrowserModel(link: ShowcaseLink(address: "https://www.apple.com")!)) {}
}
#endif
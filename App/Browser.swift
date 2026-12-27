import SoundBoxCore
import SwiftUI
import WebKit

/// 유튜브 화면. 광고를 막고, 목록에서 길게 누르면 저장 메뉴를 연다.
@MainActor @Observable
final class Browser: NSObject {
    /// 지금 보고 있는 영상
    private(set) var video: String?
    private(set) var canGoBack = false
    /// 불러오는 정도. 다 불러오면 nil
    private(set) var progress: Double?
    private(set) var problem: String?
    /// 한 번이라도 탐색을 열었을 때만 유튜브를 불러온다.
    private(set) var web: WKWebView?

    @ObservationIgnored var onLongPress: ((_ id: String, _ title: String) -> Void)?
    @ObservationIgnored var onScroll: (() -> Void)?
    @ObservationIgnored var onVideoSound: (() -> Void)?
    @ObservationIgnored private var watching: [NSKeyValueObservation] = []
    private static let home = URL(string: "https://m.youtube.com/")!

    func start() {
        guard web == nil else { return }
        let c = WKWebViewConfiguration()
        c.allowsInlineMediaPlayback = true
        c.applicationNameForUserAgent = "Version/18.0 Mobile/15E148 Safari/604.1"
        c.userContentController.addUserScript(WKUserScript(source: Self.adScript, injectionTime: .atDocumentStart, forMainFrameOnly: false))
        c.userContentController.addUserScript(WKUserScript(source: Self.touchScript, injectionTime: .atDocumentStart, forMainFrameOnly: true))
        c.userContentController.add(Relay(self), name: "soundbox")
        let w = WKWebView(frame: .zero, configuration: c)
        w.allowsLinkPreview = false
        w.allowsBackForwardNavigationGestures = false
        w.navigationDelegate = self
        w.uiDelegate = self
        w.isOpaque = false; w.backgroundColor = .clear
        // 아래 메뉴에 가린 부분까지 끌어 올려 볼 수 있게 한다.
        w.scrollView.contentInset.bottom = 110
        w.scrollView.panGestureRecognizer.addTarget(self, action: #selector(dragged))
        watching = [
            w.observe(\.url) { [weak self] w, _ in MainActor.assumeIsolated { self?.video = w.url.flatMap { VideoURL.videoID(in: $0.absoluteString) } } },
            w.observe(\.canGoBack) { [weak self] w, _ in MainActor.assumeIsolated { self?.canGoBack = w.canGoBack } },
            w.observe(\.isLoading) { [weak self] w, _ in MainActor.assumeIsolated { self?.progress = w.isLoading ? w.estimatedProgress : nil } },
            w.observe(\.estimatedProgress) { [weak self] w, _ in MainActor.assumeIsolated { self?.progress = w.isLoading ? w.estimatedProgress : nil } },
        ]
        web = w
        Task {
            // 막을 목록을 만든 뒤에 연다. 실패해도 화면은 열린다.
            if let list = try? await WKContentRuleListStore.default().compileContentRuleList(forIdentifier: "ads", encodedContentRuleList: Self.adRules) {
                c.userContentController.add(list)
            }
            w.load(URLRequest(url: Self.home))
        }
    }

    @objc private func dragged(_ g: UIPanGestureRecognizer) { if g.state == .began { onScroll?() } }

    var title: String {
        let t = web?.title ?? ""
        let name = t.hasSuffix(" - YouTube") ? String(t.dropLast(10)) : t
        return name.isEmpty || name == "YouTube" ? "유튜브 영상" : name
    }

    func back() { web?.goBack() }
    func reload() {
        problem = nil
        if let u = web?.url, u.scheme == "https" { web?.load(URLRequest(url: u)) } else { web?.load(URLRequest(url: Self.home)) }
    }
    func pauseVideo() { web?.evaluateJavaScript("document.querySelectorAll('video').forEach(v => { if (!v.muted) v.pause() })") }

    /// 링크면 그 영상을, 아니면 검색 결과를 연다.
    func go(_ text: String) {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return }
        problem = nil
        if let id = VideoURL.videoID(in: t) { return open(id) }
        var c = URLComponents(string: "https://m.youtube.com/results")!
        c.queryItems = [.init(name: "search_query", value: t)]
        c.percentEncodedQuery = c.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        web?.load(URLRequest(url: c.url!))
    }

    func open(_ id: String) { web?.load(URLRequest(url: URL(string: "https://m.youtube.com/watch?v=\(id)")!)) }

    fileprivate func received(_ body: Any) {
        guard let m = body as? [String: Any], let kind = m["kind"] as? String else { return }
        switch kind {
        case "press":
            guard let link = m["link"] as? String, let id = VideoURL.videoID(in: link) else { return }
            let t = (m["title"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            onLongPress?(id, t.isEmpty ? "유튜브 영상" : t)
        case "sound": onVideoSound?()
        default: break
        }
    }

    /// WKUserContentController가 화면을 붙잡아 두지 않게 사이에 둔다.
    private final class Relay: NSObject, WKScriptMessageHandler {
        weak var to: Browser?
        init(_ b: Browser) { to = b }
        func userContentController(_ c: WKUserContentController, didReceive m: WKScriptMessage) { to?.received(m.body) }
    }

    // MARK: 광고 막기

    private static let adRules: String = {
        let hosts = ["doubleclick\\.net", "googlesyndication\\.com", "googleadservices\\.com", "google-analytics\\.com",
                     "googletagmanager\\.com", "googletagservices\\.com", "adservice\\.google\\.com"].map { "^https?://([^/]+\\\\.)?" + $0.replacingOccurrences(of: "\\", with: "\\\\") + "/" }
        let paths = ["pagead/", "ptracking", "api/stats/ads", "get_midroll_info"].map { "^https?://([^/]+\\\\.)?youtube\\\\.com/" + $0 }
        return "[" + (hosts + paths).map { "{\"trigger\":{\"url-filter\":\"\($0)\"},\"action\":{\"type\":\"block\"}}" }.joined(separator: ",") + "]"
    }()

    /// 유튜브 응답에서 광고 정보를 지우고, 남은 광고는 건너뛴다.
    private static let adScript = #"""
    (function () {
      if (window.__soundbox) return; window.__soundbox = true;
      var KEYS = ['adPlacements', 'playerAds', 'adSlots', 'adBreakHeartbeatParams'];
      function prune(o) {
        if (!o || typeof o !== 'object') return o;
        KEYS.forEach(function (k) { if (k in o) { try { delete o[k]; } catch (e) {} } });
        if (o.playerResponse && typeof o.playerResponse === 'object') prune(o.playerResponse);
        if (Array.isArray(o)) o.forEach(function (x) { if (x && x.playerResponse) prune(x.playerResponse); });
        return o;
      }
      var parse = JSON.parse; JSON.parse = function () { return prune(parse.apply(this, arguments)); };
      var json = Response.prototype.json; Response.prototype.json = function () { return json.apply(this, arguments).then(prune); };
      var initial;
      try { Object.defineProperty(window, 'ytInitialPlayerResponse', { configurable: true, get: function () { return initial; }, set: function (v) { initial = prune(v); } }); } catch (e) {}
      var CSS = 'ytm-promoted-sparkles-web-renderer,ytm-promoted-video-renderer,ytm-companion-ad-renderer,ytm-companion-slot,ad-slot-renderer,ytm-ad-slot-renderer,ytm-promoted-sparkles-text-search-renderer,.ytp-ad-overlay-container,.ytp-ad-message-container{display:none!important}' +
        // 유튜브의 아래 메뉴는 앱의 메뉴에 가려 누를 수 없으므로 감춘다. 홈은 위쪽 로고로 간다.
        'ytm-pivot-bar-renderer{display:none!important}' +
        'a,img{-webkit-touch-callout:none!important}';
      function style() {
        if (document.getElementById('soundbox-css') || !document.documentElement) return;
        var s = document.createElement('style'); s.id = 'soundbox-css'; s.textContent = CSS;
        (document.head || document.documentElement).appendChild(s);
      }
      setInterval(function () {
        style();
        if (!document.querySelector('.ad-showing, .ad-interrupting')) return;
        var b = document.querySelector('.ytp-ad-skip-button, .ytp-ad-skip-button-modern, .ytp-skip-ad-button'); if (b) b.click();
        var v = document.querySelector('.ad-showing video, .ad-interrupting video');
        if (v && isFinite(v.duration) && v.duration > 0) v.currentTime = v.duration;
      }, 500);
    })();
    """#

    /// 영상 목록에서 길게 누른 자리의 영상을 알린다. 소리 나는 영상이 시작되면 앱의 음악을 멈추게 알린다.
    private static let touchScript = #"""
    (function () {
      function send(m) { try { window.webkit.messageHandlers.soundbox.postMessage(m); } catch (e) {} }
      var timer = null, x = 0, y = 0, held = false;
      var LINK = 'a[href*="/watch?v="], a[href*="/shorts/"], a[href*="youtu.be/"]';
      function find(t) {
        if (!t || !t.closest || t.closest('input, textarea')) return null;
        var a = t.closest(LINK), box = t;
        for (var i = 0; !a && box && i < 7; i++) {
          box = box.parentElement; if (!box) break;
          var all = box.querySelectorAll(LINK), ids = {};
          all.forEach(function (l) { ids[l.href.replace(/&.*$/, '')] = 1; });
          if (Object.keys(ids).length > 1) return null;
          if (all.length) a = all[0];
        }
        if (!a) return null;
        var title = '', p = a;
        for (var j = 0; !title && p && j < 6; j++) {
          var h = p.querySelector && p.querySelector('h3, h4, [class*="headline"], [class*="title"]');
          if (h && h.textContent.trim()) title = h.textContent.trim();
          p = p.parentElement;
        }
        return { kind: 'press', link: a.href, title: title || a.getAttribute('aria-label') || '' };
      }
      function clear() { clearTimeout(timer); timer = null; }
      document.addEventListener('touchstart', function (e) {
        clear(); held = false;
        if (e.touches.length !== 1) return;
        x = e.touches[0].clientX; y = e.touches[0].clientY;
        var t = e.target;
        timer = setTimeout(function () { var m = find(t); if (m) { held = true; send(m); } }, 480);
      }, { passive: true, capture: true });
      document.addEventListener('touchmove', function (e) {
        var p = e.touches[0]; if (Math.abs(p.clientX - x) > 10 || Math.abs(p.clientY - y) > 10) clear();
      }, { passive: true, capture: true });
      document.addEventListener('touchend', function (e) { clear(); if (held && e.cancelable) { e.preventDefault(); e.stopPropagation(); } }, { passive: false, capture: true });
      document.addEventListener('touchcancel', clear, true);
      document.addEventListener('click', function (e) { if (held) { held = false; e.preventDefault(); e.stopPropagation(); } }, true);
      function sound(e) { var v = e.target; if (v && v.tagName === 'VIDEO' && !v.muted && v.volume > 0 && !v.paused) send({ kind: 'sound' }); }
      document.addEventListener('playing', sound, true);
      document.addEventListener('volumechange', sound, true);
    })();
    """#
}

extension Browser: WKNavigationDelegate, WKUIDelegate {
    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction) async -> WKNavigationActionPolicy {
        guard let u = action.request.url else { return .cancel }
        if action.targetFrame?.isMainFrame == false || u.scheme == "about" { return .allow }
        guard u.scheme == "https" || u.scheme == "http" else { return .cancel }
        let host = u.host() ?? ""
        let inside = ["youtube.com", "youtu.be", "google.com", "google.co.kr"].contains { host == $0 || host.hasSuffix("." + $0) }
        if inside { return .allow }
        // 바깥 링크는 사용자가 눌렀을 때만 사파리로 연다.
        if action.navigationType == .linkActivated { await UIApplication.shared.open(u) }
        return .cancel
    }

    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration, for action: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        // 새 창으로 여는 링크도 같은 화면에서 연다.
        if action.request.url != nil { webView.load(action.request) }
        return nil
    }

    func webView(_ webView: WKWebView, didCommit navigation: WKNavigation!) { problem = nil }
    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) { failed(error) }
    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) { failed(error) }
    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) { reload() }

    private func failed(_ error: Error) {
        let e = error as NSError
        // 다른 주소로 넘어가며 취소된 것은 오류가 아니다.
        if e.code == NSURLErrorCancelled || e.domain == "WebKitErrorDomain" { return }
        problem = "유튜브를 열지 못했습니다. 인터넷 연결을 확인해 주세요."
    }
}

private struct WebBox: UIViewRepresentable {
    let web: WKWebView
    func makeUIView(context: Context) -> UIView { let v = UIView(); put(v); return v }
    func updateUIView(_ v: UIView, context: Context) { if web.superview !== v { put(v) } }
    private func put(_ v: UIView) {
        web.frame = v.bounds; web.autoresizingMask = [.flexibleWidth, .flexibleHeight]; v.addSubview(web)
    }
}

struct BrowsePage: View {
    @Environment(Browser.self) private var browser
    @State private var text = ""
    @FocusState private var typing: Bool

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 4) {
                IconButton(symbol: "chevron.left", label: "이전 화면") { browser.back() }
                    .disabled(!browser.canGoBack).opacity(browser.canGoBack ? 1 : 0.35)
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass").font(.ui(16)).foregroundStyle(Color.sub)
                    TextField("유튜브 검색 또는 링크 붙여넣기", text: $text)
                        .font(.ui(16)).textInputAutocapitalization(.never).autocorrectionDisabled()
                        .submitLabel(.search).focused($typing).onSubmit { browser.go(text) }
                    if !text.isEmpty {
                        Button { text = ""; typing = true } label: { Image(systemName: "xmark.circle.fill").frame(width: 32, height: 44) }
                            .buttonStyle(Press()).foregroundStyle(Color.sub).accessibilityLabel("지우기")
                    }
                }
                .padding(.leading, 14).padding(.trailing, 8).frame(height: 44).background(Color.soft, in: Capsule())
            }
            .padding(.leading, 4).padding(.trailing, 12).padding(.vertical, 6)
            .overlay(alignment: .bottom) { if let p = browser.progress { ProgressView(value: min(1, p)).tint(Color.accent) } }
            ZStack {
                if let web = browser.web { WebBox(web: web) } else { Color.clear }
                if let p = browser.problem {
                    VStack(spacing: 16) {
                        Text(p).font(.ui(16)).multilineTextAlignment(.center)
                        Pill(title: "다시 열기", symbol: "arrow.clockwise", wide: false) { browser.reload() }
                    }
                    .padding(30).frame(maxWidth: .infinity, maxHeight: .infinity).background(Color.page)
                }
            }
        }
    }
}

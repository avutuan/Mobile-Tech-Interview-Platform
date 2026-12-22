//
//  HTMLContentView.swift
//  MobileTIP
//

import UIKit
import WebKit

/// Shows LeetCode question HTML or solution Markdown in a web view.
///
/// Links open in Safari. A Content-Security-Policy with a per-page nonce means only this
/// app's own scripts run, never scripts or event handlers inside the content.
class HTMLContentView: UIView, WKNavigationDelegate {

    private let webView: WKWebView = {
        let webView = WKWebView(frame: .zero, configuration: WKWebViewConfiguration())
        webView.isOpaque = false
        webView.backgroundColor = .clear
        webView.translatesAutoresizingMaskIntoConstraints = false
        return webView
    }()

    override init(frame: CGRect) {
        super.init(frame: frame)
        setUp()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setUp()
    }

    private func setUp() {
        webView.navigationDelegate = self
        addSubview(webView)
        NSLayoutConstraint.activate([
            webView.topAnchor.constraint(equalTo: topAnchor),
            webView.bottomAnchor.constraint(equalTo: bottomAnchor),
            webView.leadingAnchor.constraint(equalTo: leadingAnchor),
            webView.trailingAnchor.constraint(equalTo: trailingAnchor),
        ])
    }

    /// Shows an HTML fragment as-is.
    func showHTML(_ html: String, baseURL: URL?) {
        load(body: html, script: nil, nonce: UUID().uuidString, baseURL: baseURL)
    }

    /// Converts LeetCode solution Markdown (with `$…$` / `$$…$$` maths) to HTML and shows it.
    /// `fallbackURL` is linked in place of embeds that can't play in the app.
    func showMarkdown(_ markdown: String, baseURL: URL?, fallbackURL: URL?) {
        guard let markedURL = Bundle.main.url(forResource: "marked.min", withExtension: "js"),
              let marked = try? String(contentsOf: markedURL, encoding: .utf8) else {
            showHTML("<pre>\(Self.escapeHTML(markdown))</pre>", baseURL: baseURL)
            return
        }

        let input = Self.jsonLiteral(["markdown": markdown, "fallbackURL": fallbackURL?.absoluteString ?? ""])
        // The script loads KaTeX itself, so it needs the page's nonce.
        let nonce = UUID().uuidString
        let script = marked + "\n" + Self.renderMarkdownScript(input: input, nonce: nonce)
        load(body: "<div id=\"content\"></div>", script: script, nonce: nonce, baseURL: baseURL)
    }

    private func load(body: String, script: String?, nonce: String, baseURL: URL?) {
        let scriptTag = script.map { "<script nonce=\"\(nonce)\">\($0)</script>" } ?? ""
        let html = """
        <!doctype html>
        <html>
        <head>
        <meta charset="utf-8">
        <meta name="viewport" content="width=device-width, initial-scale=1">
        <meta http-equiv="Content-Security-Policy" content="default-src 'none'; img-src https: data:; style-src 'unsafe-inline' https://cdn.jsdelivr.net; font-src https://cdn.jsdelivr.net; script-src 'nonce-\(nonce)'">
        <style>\(Self.css)</style>
        </head>
        <body>
        \(body)
        \(scriptTag)
        </body>
        </html>
        """
        webView.loadHTMLString(html, baseURL: baseURL)
    }

    // MARK: - WKNavigationDelegate

    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction, decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        guard navigationAction.navigationType == .linkActivated, let url = navigationAction.request.url else {
            decisionHandler(.allow)
            return
        }

        // "#section" links scroll within the page.
        if url.fragment != nil, let current = webView.url, Self.withoutFragment(url) == Self.withoutFragment(current) {
            decisionHandler(.allow)
            return
        }

        if url.scheme == "https" || url.scheme == "http" {
            UIApplication.shared.open(url)
        }
        decisionHandler(.cancel)
    }

    private static func withoutFragment(_ url: URL) -> URL? {
        var components = URLComponents(url: url, resolvingAgainstBaseURL: false)
        components?.fragment = nil
        return components?.url
    }

    // MARK: - Page pieces

    /// Renders the Markdown straight away, with maths shown as code. If there is any maths,
    /// it then loads KaTeX (pinned, with integrity hashes) without blocking the page and
    /// typesets the maths once it arrives.
    ///
    /// Maths is pulled out before Markdown parsing so underscores, asterisks and backslashes
    /// inside it survive.
    /// Code spans and fenced code blocks are left alone, since `$` there isn't maths.
    private static func renderMarkdownScript(input: String, nonce: String) -> String {
        """
        (function () {
          var input = \(input);
          var maths = [];

          function stash(tex) {
            maths.push(tex);
            return '@@MATH' + (maths.length - 1) + '@@';
          }

          function protectMaths(text) {
            return text
              .replace(/\\$\\$([\\s\\S]+?)\\$\\$/g, function (_, tex) { return stash(tex); })
              // $…$ with no space just inside the dollars, not \\$ and not part of $$.
              .replace(/(^|[^\\\\$])\\$(?![\\s$])([^$\\n]+?)(?<![\\s\\\\])\\$(?!\\$)/g, function (_, before, tex) {
                return before + stash(tex);
              });
          }

          var source = input.markdown
            .replace(/^\\s*\\[TOC\\]\\s*$/gm, '')
            .split(/(```[\\s\\S]*?```|`[^`\\n]*`)/)
            .map(function (part, index) { return index % 2 ? part : protectMaths(part); })
            .join('');

          var container = document.getElementById('content');
          container.innerHTML = marked.parse(source);

          container.querySelectorAll('iframe, .video-preview').forEach(function (embed) {
            var note = document.createElement('p');
            note.className = 'embed-note';
            if (input.fallbackURL) {
              var link = document.createElement('a');
              link.href = input.fallbackURL;
              link.textContent = 'This part is interactive. View it on LeetCode.';
              note.appendChild(link);
            } else {
              note.textContent = 'This part is interactive and only available on LeetCode.';
            }
            embed.replaceWith(note);
          });

          var walker = document.createTreeWalker(container, NodeFilter.SHOW_TEXT);
          var textNodes = [];
          while (walker.nextNode()) { textNodes.push(walker.currentNode); }
          textNodes.forEach(function (node) {
            if (node.nodeValue.indexOf('@@MATH') === -1) { return; }
            var fragment = document.createDocumentFragment();
            node.nodeValue.split(/(@@MATH\\d+@@)/).forEach(function (part) {
              var match = part.match(/^@@MATH(\\d+)@@$/);
              if (!match) { fragment.appendChild(document.createTextNode(part)); return; }
              var span = document.createElement('span');
              span.className = 'math';
              span.dataset.tex = maths[Number(match[1])];
              var code = document.createElement('code');
              code.textContent = span.dataset.tex;
              span.appendChild(code);
              fragment.appendChild(span);
            });
            node.replaceWith(fragment);
          });

          if (maths.length === 0) { return; }

          var stylesheet = document.createElement('link');
          stylesheet.rel = 'stylesheet';
          stylesheet.href = 'https://cdn.jsdelivr.net/npm/katex@0.16.11/dist/katex.min.css';
          stylesheet.integrity = 'sha384-nB0miv6/jRmo5UMMR1wu3Gz6NLsoTkbqJghGIsx//Rlm+ZU03BU6SQNC66uf4l5+';
          stylesheet.crossOrigin = 'anonymous';
          document.head.appendChild(stylesheet);

          var script = document.createElement('script');
          script.src = 'https://cdn.jsdelivr.net/npm/katex@0.16.11/dist/katex.min.js';
          script.integrity = 'sha384-7zkQWkzuo3B5mTepMUcHkMB5jZaolc2xDwL6VFqjFALcbeS9Ggm/Yr2r3Dy4lfFg';
          script.crossOrigin = 'anonymous';
          script.nonce = '\(nonce)';
          script.onload = function () {
            container.querySelectorAll('span.math').forEach(function (span) {
              try { katex.render(span.dataset.tex, span, { throwOnError: false }); } catch (e) {}
            });
          };
          document.head.appendChild(script);
        })();
        """
    }

    private static let css = """
    :root { color-scheme: light dark; }
    body { font: -apple-system-body; margin: 8px; word-wrap: break-word; }
    img { max-width: 100%; height: auto; }
    pre { white-space: pre-wrap; padding: 8px; border-radius: 6px; background: rgba(127, 127, 127, 0.12); }
    code { font-family: ui-monospace, Menlo, monospace; font-size: 0.9em; }
    p code, li code { padding: 1px 4px; border-radius: 4px; background: rgba(127, 127, 127, 0.12); }
    table { border-collapse: collapse; }
    td, th { border: 1px solid rgba(127, 127, 127, 0.4); padding: 4px 6px; }
    details { margin: 8px 0; padding: 8px; border-radius: 6px; background: rgba(127, 127, 127, 0.12); }
    summary { font-weight: 600; }
    .embed-note { font-style: italic; }
    .katex-display, .katex { overflow-x: auto; overflow-y: hidden; }
    """

    static func escapeHTML(_ text: String) -> String {
        text.replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
    }

    /// A JSON object literal, safe to embed inside a `<script>` element.
    private static func jsonLiteral(_ object: [String: String]) -> String {
        let data = (try? JSONSerialization.data(withJSONObject: object)) ?? Data("{}".utf8)
        // Stop "</script>" in the content from closing the script element early.
        return String(decoding: data, as: UTF8.self).replacingOccurrences(of: "</", with: "<\\/")
    }
}

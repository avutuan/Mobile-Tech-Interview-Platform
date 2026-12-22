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
        load(body: html, extraHead: "", script: nil, baseURL: baseURL)
    }

    /// Converts LeetCode solution Markdown (with `$$…$$` maths) to HTML and shows it.
    /// `fallbackURL` is linked in place of embeds that can't play in the app.
    func showMarkdown(_ markdown: String, baseURL: URL?, fallbackURL: URL?) {
        guard let markedURL = Bundle.main.url(forResource: "marked.min", withExtension: "js"),
              let marked = try? String(contentsOf: markedURL, encoding: .utf8) else {
            showHTML("<pre>\(Self.escapeHTML(markdown))</pre>", baseURL: baseURL)
            return
        }

        let input = Self.jsonLiteral(["markdown": markdown, "fallbackURL": fallbackURL?.absoluteString ?? ""])
        let script = marked + "\n" + Self.renderMarkdownScript(input: input)
        load(body: "<div id=\"content\"></div>", extraHead: Self.katexHead, script: script, baseURL: baseURL)
    }

    private func load(body: String, extraHead: String, script: String?, baseURL: URL?) {
        let nonce = UUID().uuidString
        let scriptTag = script.map { "<script nonce=\"\(nonce)\">\($0)</script>" } ?? ""
        let html = """
        <!doctype html>
        <html>
        <head>
        <meta charset="utf-8">
        <meta name="viewport" content="width=device-width, initial-scale=1">
        <meta http-equiv="Content-Security-Policy" content="default-src 'none'; img-src https: data:; style-src 'unsafe-inline' https://cdn.jsdelivr.net; font-src https://cdn.jsdelivr.net; script-src 'nonce-\(nonce)' https://cdn.jsdelivr.net">
        \(extraHead.replacingOccurrences(of: "NONCE", with: nonce))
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
        if navigationAction.navigationType == .linkActivated, let url = navigationAction.request.url {
            UIApplication.shared.open(url)
            decisionHandler(.cancel)
        } else {
            decisionHandler(.allow)
        }
    }

    // MARK: - Page pieces

    private static let katexHead = """
    <link rel="stylesheet" href="https://cdn.jsdelivr.net/npm/katex@0.16.11/dist/katex.min.css" integrity="sha384-nB0miv6/jRmo5UMMR1wu3Gz6NLsoTkbqJghGIsx//Rlm+ZU03BU6SQNC66uf4l5+" crossorigin="anonymous">
    <script nonce="NONCE" src="https://cdn.jsdelivr.net/npm/katex@0.16.11/dist/katex.min.js" integrity="sha384-7zkQWkzuo3B5mTepMUcHkMB5jZaolc2xDwL6VFqjFALcbeS9Ggm/Yr2r3Dy4lfFg" crossorigin="anonymous"></script>
    """

    /// Pulls `$$…$$` maths out before Markdown parsing (so `_` and `\\` survive), renders the
    /// Markdown, then renders the maths with KaTeX if it loaded, or shows it as code if not.
    private static func renderMarkdownScript(input: String) -> String {
        """
        (function () {
          var input = \(input);
          var maths = [];
          var source = input.markdown
            .replace(/^\\s*\\[TOC\\]\\s*$/gm, '')
            .replace(/\\$\\$([\\s\\S]+?)\\$\\$/g, function (_, tex) {
              maths.push(tex);
              return '@@MATH' + (maths.length - 1) + '@@';
            });

          var container = document.getElementById('content');
          container.innerHTML = marked.parse(source);

          container.querySelectorAll('iframe').forEach(function (frame) {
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
            frame.replaceWith(note);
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
              var tex = maths[Number(match[1])];
              var span = document.createElement('span');
              if (window.katex) {
                try { katex.render(tex, span, { throwOnError: false }); }
                catch (e) { span.textContent = tex; }
              } else {
                var code = document.createElement('code');
                code.textContent = tex;
                span.appendChild(code);
              }
              fragment.appendChild(span);
            });
            node.replaceWith(fragment);
          });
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

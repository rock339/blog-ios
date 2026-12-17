import SwiftUI
import WebKit

struct MarkdownPreviewView: UIViewRepresentable {
    let html: String

    func makeUIView(context: Context) -> WKWebView {
        let webView = WKWebView()
        webView.isOpaque = false
        webView.backgroundColor = .clear
        webView.scrollView.backgroundColor = .clear
        return webView
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {
        uiView.loadHTMLString(Self.document(html: html), baseURL: nil)
    }

    static func document(html: String) -> String {
        """
        <!doctype html>
        <html lang="zh-CN">
        <head>
        <meta charset="utf-8">
        <meta name="viewport" content="width=device-width, initial-scale=1">
        <style>
        :root { color-scheme: light dark; }
        body {
            margin: 0;
            padding: 18px 16px 40px;
            background: #F6F1E7;
            color: #201D19;
            font: 16px/1.75 -apple-system, "PingFang SC", "Helvetica Neue", sans-serif;
            word-break: break-word;
        }
        h1, h2, h3, h4 { font-family: "Songti SC", "New York", Georgia, serif; line-height: 1.35; margin: 1.4em 0 0.6em; }
        h1 { font-size: 1.7em; } h2 { font-size: 1.4em; } h3 { font-size: 1.18em; }
        p { margin: 0.8em 0; }
        a { color: #AF432A; }
        blockquote { margin: 1em 0; padding: 0.2em 1em; border-left: 3px solid #AF432A; color: #665D51; }
        code { font-family: ui-monospace, SFMono-Regular, Menlo, monospace; font-size: 0.9em; background: #EDE5D7; padding: 2px 5px; border-radius: 4px; }
        pre { background: #201D19; color: #F4EFE5; padding: 14px; border-radius: 10px; overflow-x: auto; }
        pre code { background: transparent; padding: 0; color: inherit; }
        img { max-width: 100%; height: auto; border-radius: 8px; }
        table { border-collapse: collapse; width: 100%; }
        th, td { border: 1px solid #D9D0C1; padding: 6px 8px; }
        hr { border: 0; border-top: 1px solid #D9D0C1; margin: 1.6em 0; }
        @media (prefers-color-scheme: dark) {
            body { background: #151411; color: #ECE7DC; }
            blockquote { color: #B2A795; }
            code { background: #2B2722; }
            a { color: #E05D3E; }
            th, td { border-color: #3C372F; }
            hr { border-top-color: #3C372F; }
        }
        </style>
        </head>
        <body>\(html)</body>
        </html>
        """
    }
}

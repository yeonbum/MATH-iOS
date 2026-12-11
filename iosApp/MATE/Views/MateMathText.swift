import SwiftUI
import WebKit

/// Keep streaming text in native SwiftUI. Creating/reloading a WKWebView for
/// every token causes dark flashes, flickering and expensive relayouts.
/// Render KaTeX only once the assistant turn is no longer streaming.
struct MateMathText: View {
    let text: String
    var isStreaming = false
    @State private var height: CGFloat = 60

    // Math rendering must not depend on how many characters were generated.
    // Both \(...\)/\[...\] and the widely used $...$/$$...$$ are supported.
    private var containsMath: Bool {
        if text.contains("\\(") || text.contains("\\[") || text.contains("$$") {
            return true
        }
        // A single dollar sign (e.g. a price) must not force math rendering.
        // Detect an actual balanced inline math pair instead.
        return text.range(of: #"(?<!\\)\$(?!\$)[^\n$]+(?<!\\)\$"#,
                          options: .regularExpression) != nil
    }

    var body: some View {
        if !isStreaming,
           containsMath,
           Bundle.main.url(forResource: "katex.min", withExtension: "js", subdirectory: "katex") != nil {
            MateMathWeb(text: text, height: $height)
                // The old 840pt maximum clipped longer solutions.
                .frame(height: max(50, height))
        } else {
            Text(text)
                .font(.body)
                .foregroundStyle(.primary)
                .textSelection(.enabled)
        }
    }
}

private struct MateMathWeb: UIViewRepresentable {
    @Environment(\.colorScheme) private var colorScheme
    let text: String
    @Binding var height: CGFloat

    func makeCoordinator() -> Coordinator { Coordinator(height: $height) }

    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        let content = WKUserContentController()
        content.add(context.coordinator, name: "height")
        config.userContentController = content
        let view = WKWebView(frame: .zero, configuration: config)
        view.backgroundColor = .clear
        view.underPageBackgroundColor = .clear
        view.scrollView.backgroundColor = .clear
        view.isOpaque = false
        // The surrounding SwiftUI ScrollView owns all vertical scrolling.
        view.scrollView.isScrollEnabled = false
        view.scrollView.bounces = false
        return view
    }

    func updateUIView(_ view: WKWebView, context: Context) {
        let dark = colorScheme == .dark
        view.overrideUserInterfaceStyle = dark ? .dark : .light
        guard context.coordinator.previousText != text || context.coordinator.previousDark != dark else {
            return
        }
        context.coordinator.previousText = text
        context.coordinator.previousDark = dark

        let escaped = text
            .replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
        let ink = dark ? "#F4F5FA" : "#202436"
        let scheme = dark ? "dark" : "light"
        let html = """
        <!DOCTYPE html><html><head>
        <meta name="viewport" content="width=device-width,initial-scale=1,maximum-scale=1">
        <meta name="color-scheme" content="light dark">
        <link rel="stylesheet" href="katex/katex.min.css">
        <style>
          html { color-scheme: \(scheme); }
          html, body { margin:0; padding:0; background:transparent !important;
            color:\(ink) !important; font:16px -apple-system,BlinkMacSystemFont,sans-serif; }
          body { overflow-wrap:anywhere; }
          pre { margin:0; padding:0 0 3px; white-space:pre-wrap; overflow-wrap:anywhere;
            font:inherit; line-height:1.55; color:inherit; }
          .katex { color:inherit; }
          .katex-display { overflow-x:auto; overflow-y:hidden; padding:2px 0; }
        </style></head>
        <body><pre id="answer">\(escaped)</pre>
        <script src="katex/katex.min.js"></script>
        <script src="katex/auto-render.min.js"></script>
        <script>
          const answer = document.getElementById('answer');
          if (typeof renderMathInElement === 'function') {
            renderMathInElement(answer, {
              delimiters: [
                {left:'\\\\(', right:'\\\\)', display:false},
                {left:'\\\\[', right:'\\\\]', display:true},
                {left:'$$', right:'$$', display:true},
                {left:'$', right:'$', display:false}
              ], throwOnError:false
            });
          }
          function reportHeight() {
            const measured = Math.ceil(Math.max(
              answer.getBoundingClientRect().height,
              answer.scrollHeight, document.body.scrollHeight,
              document.documentElement.scrollHeight
            )) + 4;
            if (Number.isFinite(measured)) {
              window.webkit.messageHandlers.height.postMessage(Math.max(50, measured));
            }
          }
          new ResizeObserver(reportHeight).observe(answer);
          window.addEventListener('load', reportHeight);
          requestAnimationFrame(reportHeight);
          setTimeout(reportHeight, 180);
          setTimeout(reportHeight, 600);
        </script></body></html>
        """
        view.loadHTMLString(html, baseURL: Bundle.main.resourceURL)
    }

    final class Coordinator: NSObject, WKScriptMessageHandler {
        @Binding var height: CGFloat
        var previousText: String?
        var previousDark: Bool?

        init(height: Binding<CGFloat>) { _height = height }

        func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
            guard let raw = message.body as? NSNumber else { return }
            let measured = CGFloat(truncating: raw)
            guard measured.isFinite, measured >= 50 else { return }
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                if abs(self.height - measured) > 1 { self.height = measured }
            }
        }
    }
}

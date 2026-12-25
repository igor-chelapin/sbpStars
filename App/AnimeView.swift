import SwiftUI
import WebKit

struct Short: Decodable, Identifiable, Equatable {
    let id: String
    let t: String
    let ar: String
    let art: String
}

/// Anime shorts through the Z.P.R. server, the same feed the messenger uses.
@MainActor
final class AnimeFeed: ObservableObject {
    @Published var items: [Short] = []
    @Published var problem = ""
    private var next = ""
    private var busy = false
    private var ended = false

    private struct Page: Decodable { let data: [Short]?; let next: String?; let error: String? }

    func more() async {
        if busy || ended { return }
        busy = true
        defer { busy = false }
        var parts = URLComponents(string: "https://zpr-web.online/talk/api/yts")!
        parts.queryItems = [URLQueryItem(name: "q", value: "аниме на русском")] + (next.isEmpty ? [] : [URLQueryItem(name: "t", value: next)])
        do {
            let (data, _) = try await URLSession.shared.data(from: parts.url!)
            let page = try JSONDecoder().decode(Page.self, from: data)
            if let e = page.error { problem = e; return }
            var seen = Set(items.map(\.id))
            // keep videos whose title or channel is in Russian
            var fresh = (page.data ?? []).filter { s in
                (s.t + s.ar).range(of: "[а-яА-ЯёЁ]", options: .regularExpression) != nil && seen.insert(s.id).inserted
            }
            if items.isEmpty { fresh.shuffle() }
            items += fresh
            next = page.next ?? ""
            ended = next.isEmpty
            problem = ""
        } catch {
            problem = "Лента не загрузилась. Проверь интернет."
        }
    }
}

struct Player: UIViewRepresentable {
    let id: String
    let playing: Bool
    let muted: Bool

    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.allowsInlineMediaPlayback = true
        config.mediaTypesRequiringUserActionForPlayback = []
        let web = WKWebView(frame: .zero, configuration: config)
        web.isOpaque = false
        web.backgroundColor = .black
        web.scrollView.isScrollEnabled = false
        web.isUserInteractionEnabled = false
        // YouTube refuses embeds without a referrer, hence the base URL.
        let src = "https://www.youtube.com/embed/\(id)?autoplay=1&playsinline=1&controls=0&loop=1&playlist=\(id)&rel=0&enablejsapi=1&mute=\(muted ? 1 : 0)"
        web.loadHTMLString("""
        <meta name="viewport" content="width=device-width,initial-scale=1">
        <body style="margin:0;background:#000"><iframe id="p" src="\(src)" referrerpolicy="strict-origin-when-cross-origin"
        allow="autoplay; encrypted-media" style="border:0;width:100vw;height:100vh"></iframe></body>
        """, baseURL: URL(string: "https://zpr-web.online"))
        return web
    }

    func updateUIView(_ web: WKWebView, context: Context) {
        for command in [playing ? "playVideo" : "pauseVideo", muted ? "mute" : "unMute"] {
            web.evaluateJavaScript("document.getElementById('p')?.contentWindow.postMessage(JSON.stringify({event:'command',func:'\(command)',args:[]}),'*')")
        }
    }

    static func dismantleUIView(_ web: WKWebView, coordinator: ()) { web.loadHTMLString("", baseURL: nil) }
}

struct AnimeView: View {
    @StateObject private var feed = AnimeFeed()
    @State private var current: String?
    @State private var playing = true
    @State private var muted = false
    @State private var visible = false

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(feed.items) { s in
                        page(s).containerRelativeFrame([.horizontal, .vertical]).id(s.id)
                    }
                }
                .scrollTargetLayout()
            }
            .scrollTargetBehavior(.paging)
            .scrollPosition(id: $current)
            .scrollIndicators(.hidden)
            if feed.items.isEmpty {
                VStack(spacing: 10) {
                    if feed.problem.isEmpty { ProgressView() }
                    else {
                        Text(feed.problem)
                        Button("Ещё раз") { Task { await feed.more() } }.buttonStyle(.glass)
                    }
                }
            }
        }
        .task { if feed.items.isEmpty { await feed.more(); current = feed.items.first?.id } }
        .onChange(of: current) {
            playing = true
            if let i = feed.items.firstIndex(where: { $0.id == current }), i > feed.items.count - 6 { Task { await feed.more() } }
        }
        .onAppear { visible = true; playing = true }
        .onDisappear { visible = false }
    }

    private func page(_ s: Short) -> some View {
        ZStack(alignment: .bottomLeading) {
            if s.id == current && visible {
                Player(id: s.id, playing: playing, muted: muted).id(s.id)
            } else {
                AsyncImage(url: URL(string: s.art)) { $0.resizable().scaledToFit() } placeholder: { Color.black }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            Color.clear.contentShape(Rectangle()).onTapGesture { playing.toggle() }
            HStack(alignment: .bottom) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(s.t).font(.subheadline.bold()).lineLimit(2)
                    Text(s.ar).font(.caption)
                }
                .shadow(color: .black, radius: 4)
                .allowsHitTesting(false)
                Spacer()
                Button { muted.toggle() } label: { Image(systemName: muted ? "speaker.slash.fill" : "speaker.wave.2.fill").frame(width: 30, height: 30) }
                    .buttonStyle(.glass)
            }
            .padding(14)
        }
        .clipped()
    }
}

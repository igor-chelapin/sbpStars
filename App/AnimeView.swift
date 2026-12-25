import SwiftUI
import WebKit

struct Short: Codable, Identifiable, Equatable {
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
    private(set) var query = ""   // empty: the Russian anime feed
    private var generation = 0

    func search(_ text: String) async {
        query = text.trimmingCharacters(in: .whitespaces)
        generation += 1
        items = []; next = ""; ended = false; busy = false; problem = ""
        await more()
    }
    func show(_ list: [Short]) {
        generation += 1
        items = list; next = ""; ended = true; busy = false; problem = ""
    }

    private struct Page: Decodable { let data: [Short]?; let next: String?; let error: String? }

    func more() async {
        if busy || ended { return }
        busy = true
        let mine = generation
        defer { if mine == generation { busy = false } }
        var parts = URLComponents(string: "https://zpr-web.online/talk/api/yts")!
        parts.queryItems = [URLQueryItem(name: "q", value: query.isEmpty ? "аниме на русском" : query + " аниме")] + (next.isEmpty ? [] : [URLQueryItem(name: "t", value: next)])
        do {
            let (data, _) = try await URLSession.shared.data(from: parts.url!)
            let page = try JSONDecoder().decode(Page.self, from: data)
            if mine != generation { return }
            if let e = page.error { problem = e; return }
            var seen = Set(items.map(\.id))
            // keep videos whose title or channel is in Russian
            var fresh = (page.data ?? []).filter { s in
                (!query.isEmpty || (s.t + s.ar).range(of: "[а-яА-ЯёЁ]", options: .regularExpression) != nil) && seen.insert(s.id).inserted
            }
            if items.isEmpty && query.isEmpty { fresh.shuffle() }
            items += fresh
            next = page.next ?? ""
            ended = next.isEmpty
            problem = ""
        } catch {
            problem = "Лента не загрузилась. Проверь интернет."
        }
    }
}

/// One web player for the whole feed: it stays alive, so the next video starts without a new tap.
@MainActor
final class PlayerBox: ObservableObject {
    let web: WKWebView
    private var loaded = false
    private var wanted = ("", true, false)

    init() {
        let config = WKWebViewConfiguration()
        config.allowsInlineMediaPlayback = true
        config.mediaTypesRequiringUserActionForPlayback = []
        web = WKWebView(frame: CGRect(x: 0, y: 0, width: 360, height: 640), configuration: config)
        web.isOpaque = false
        web.backgroundColor = .clear
        web.scrollView.isScrollEnabled = false
        web.isUserInteractionEnabled = false
    }

    func set(id: String, playing: Bool, muted: Bool) {
        wanted = (id, playing, muted)
        if !loaded {
            loaded = true
            // YouTube refuses embeds without a referrer, hence the base URL.
            web.loadHTMLString(PlayerBox.page, baseURL: URL(string: "https://zpr-web.online"))
        }
        send()
        // The page may still be loading: repeat the last wish a little later.
        Task {
            for _ in 0..<6 {
                try? await Task.sleep(for: .milliseconds(700))
                if wanted.0 != id { return }
                send()
            }
        }
    }

    private func send() {
        web.evaluateJavaScript("typeof set === 'function' && set('\(wanted.0.filter { $0.isLetter || $0.isNumber || $0 == "-" || $0 == "_" })', \(wanted.1), \(!wanted.2))")
    }

    // Starts muted when iOS refuses sound, then turns the sound on once the video is running.
    private static let page = """
    <meta name="viewport" content="width=device-width,initial-scale=1">
    <body style="margin:0;background:transparent"><style>iframe{border:0;width:100vw;height:100vh}</style><div id="p"></div>
    <script>
    var player, ready = false, id = '', shown = '', play = true, sound = true, stuck = 0, silent = false, asked = 0;
    function set(v, p, s) {
      if (s !== sound) { silent = false; asked = 0; }
      id = v; play = p; sound = s; tick();
    }
    function tick() {
      if (!ready || !id) return;
      if (shown !== id) { shown = id; stuck = 0; asked = 0; silent = false; player.mute(); player.loadVideoById(id); return; }
      var state = player.getPlayerState();
      if (!play) { if (state === 1 || state === 3) player.pauseVideo(); return; }
      if (state === 1) {
        stuck = 0;
        if (!sound || silent) { if (!player.isMuted()) player.mute(); }
        else if (player.isMuted() && asked < 2) { asked++; player.unMute(); }
        return;
      }
      if (state === 3) return;
      stuck++;
      if (asked > 0) silent = true;
      if (stuck > 1) player.mute();
      player.playVideo();
    }
    function onYouTubeIframeAPIReady() {
      player = new YT.Player('p', {
        playerVars: { autoplay: 1, mute: 1, playsinline: 1, controls: 0, rel: 0, cc_load_policy: 0, iv_load_policy: 3, origin: 'https://zpr-web.online' },
        events: {
          onReady: function () { ready = true; tick(); setInterval(tick, 500); },
          onStateChange: function (e) {
            if (e.data === 1) { player.unloadModule('captions'); player.unloadModule('cc'); tick(); }
            if (e.data === 0) { player.seekTo(0); player.playVideo(); }
          }
        }
      });
    }
    </script>
    <script src="https://www.youtube.com/iframe_api"></script>
    """
}

/// Puts the shared web view into the page that is on screen.
struct Player: UIViewRepresentable {
    let box: PlayerBox
    let id: String
    let playing: Bool
    let muted: Bool

    func makeUIView(context: Context) -> UIView { UIView() }

    func updateUIView(_ holder: UIView, context: Context) {
        if box.web.superview !== holder {
            box.web.removeFromSuperview()
            box.web.frame = holder.bounds
            box.web.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            holder.addSubview(box.web)
        }
        box.set(id: id, playing: playing, muted: muted)
    }
}

struct AnimeView: View {
    @EnvironmentObject var store: Store
    @StateObject private var feed = AnimeFeed()
    @StateObject private var box = PlayerBox()
    @State private var searching = false
    @State private var text = ""
    @State private var favorites = false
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
            .clipped()
            VStack(spacing: 10) {
                if let item = feed.items.first(where: { $0.id == current }) {
                    side(store.liked.contains(item) ? "heart.fill" : "heart") { like(item) }
                }
                side("magnifyingglass") { searching = true }
                side("star") { favorites = true }
                side(muted ? "speaker.slash.fill" : "speaker.wave.2.fill") { muted.toggle() }
            }
            .padding(14)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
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
        .alert("Найти аниме", isPresented: $searching) {
            TextField("Название", text: $text)
            Button("Искать") { Task { await feed.search(text); current = feed.items.first?.id } }
            Button("Обычная лента") { text = ""; Task { await feed.search(""); current = feed.items.first?.id } }
            Button("Отмена", role: .cancel) {}
        }
        .sheet(isPresented: $favorites) {
            NavigationStack {
                List {
                    ForEach(store.liked) { item in
                        Button { open(item) } label: {
                            VStack(alignment: .leading) { Text(item.t).lineLimit(2); Text(item.ar).font(.caption).foregroundStyle(.secondary) }
                        }
                    }
                    .onDelete { store.liked.remove(atOffsets: $0) }
                    if store.liked.isEmpty { Text("Нажми сердечко на ролике, и он появится здесь.") }
                }
                .navigationTitle("Избранное")
            }
        }
        .task { if feed.items.isEmpty { await feed.more(); current = feed.items.first?.id } }
        .onChange(of: current) {
            playing = true
            if let i = feed.items.firstIndex(where: { $0.id == current }), i > feed.items.count - 6 { Task { await feed.more() } }
        }
        .onAppear { visible = true; playing = true }
        .onDisappear { visible = false; box.set(id: current ?? "", playing: false, muted: muted) }
    }

    private func side(_ icon: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) { Image(systemName: icon).frame(width: 30, height: 30) }.buttonStyle(.glass)
    }
    private func like(_ item: Short) {
        if let i = store.liked.firstIndex(of: item) { store.liked.remove(at: i) } else { store.liked.insert(item, at: 0) }
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
    }
    private func open(_ item: Short) {
        favorites = false
        let start = store.liked.firstIndex(of: item) ?? 0
        feed.show(Array(store.liked[start...] + store.liked[..<start]))
        current = item.id
    }

    private func page(_ s: Short) -> some View {
        ZStack(alignment: .bottomLeading) {
            if s.id == current && visible {
                Player(box: box, id: s.id, playing: playing, muted: muted).id(s.id)
            } else {
                AsyncImage(url: URL(string: s.art)) { $0.resizable().scaledToFit() } placeholder: { Color.black }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            Color.clear.contentShape(Rectangle())
                .onTapGesture(count: 2) { if !store.liked.contains(s) { like(s) } }
                .onTapGesture { playing.toggle() }
            HStack(alignment: .bottom) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(s.t).font(.subheadline.bold()).lineLimit(2)
                    Text(s.ar).font(.caption)
                }
                .shadow(color: .black, radius: 4)
                .allowsHitTesting(false)
                Spacer(minLength: 70)
            }
            .padding(14)
        }
        .clipped()
    }
}

import SwiftUI

@main struct PlayerApp: App {
    var body: some Scene {
        WindowGroup {
            TabView {
                SearchView().tabItem { Label("Movies", systemImage: "film") }
                FilesView().tabItem { Label("Files", systemImage: "folder") }
                SettingsView().tabItem { Label("Settings", systemImage: "gear") }
            }.preferredColorScheme(.dark)
        }
    }
}

struct Video: Identifiable { let id = UUID(); let url: URL }

struct Item: Decodable, Identifiable {
    let id: Int
    let title: String?, name: String?, poster_path: String?, overview: String?, media_type: String?
    var label: String { title ?? name ?? "" }
    var isTV: Bool { media_type == "tv" }
}
struct Results: Decodable { let results: [Item] }
struct IDs: Decodable { let imdb_id: String? }
struct Stream: Decodable { let name: String?, title: String?, description: String?, url: String? }
struct Streams: Decodable { let streams: [Stream] }

func get<T: Decodable>(_ s: String) async throws -> T {
    guard let u = URL(string: s) else { throw URLError(.badURL) }
    let (d, _) = try await URLSession.shared.data(from: u)
    return try JSONDecoder().decode(T.self, from: d)
}
let tmdb = "https://api.themoviedb.org/3"

struct SearchView: View {
    @AppStorage("key") var key = ""
    @State var query = ""
    @State var items: [Item] = []
    @State var message = ""
    var body: some View {
        NavigationStack {
            List {
                if !message.isEmpty { Text(message) }
                ForEach(items) { item in
                    NavigationLink {
                        DetailView(item: item)
                    } label: {
                        HStack {
                            AsyncImage(url: URL(string: "https://image.tmdb.org/t/p/w185\(item.poster_path ?? "")")) { $0.resizable().scaledToFit() } placeholder: { Color.gray }
                                .frame(width: 60, height: 90)
                            Text(item.label)
                        }
                    }
                }
            }
            .navigationTitle("Movies")
            .searchable(text: $query)
            .onSubmit(of: .search) { Task { await load() } }
            .task { if items.isEmpty { await load() } }
        }
    }
    func load() async {
        guard !key.isEmpty else { message = "Add your TMDB API key in Settings, then search."; return }
        let q = query.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? ""
        let path = q.isEmpty ? "trending/all/week?" : "search/multi?query=\(q)&"
        do {
            let r: Results = try await get("\(tmdb)/\(path)api_key=\(key)")
            items = r.results.filter { $0.media_type != "person" }
            message = ""
        } catch { message = "Could not load. Check your key and connection." }
    }
}

struct DetailView: View {
    let item: Item
    @AppStorage("key") var key = ""
    @AppStorage("addons") var addons = ""
    @State var season = 1
    @State var episode = 1
    @State var streams: [Stream] = []
    @State var status = ""
    @State var video: Video?
    var body: some View {
        List {
            Text(item.overview ?? "")
            if item.isTV {
                Stepper("Season \(season)", value: $season, in: 1...60)
                Stepper("Episode \(episode)", value: $episode, in: 1...2000)
            }
            Button("Find streams") { Task { await find() } }
            if !status.isEmpty { Text(status) }
            ForEach(Array(streams.enumerated()), id: \.offset) { _, s in
                Button {
                    if let u = URL(string: s.url ?? "") { video = Video(url: u) }
                } label: {
                    Text([s.name, s.title ?? s.description].compactMap { $0 }.joined(separator: "\n"))
                }
            }
        }
        .navigationTitle(item.label)
        .fullScreenCover(item: $video) { PlayerView(url: $0.url) }
    }
    func find() async {
        status = "Loading…"; streams = []
        let type = item.isTV ? "series" : "movie"
        guard let ids: IDs = try? await get("\(tmdb)/\(item.isTV ? "tv" : "movie")/\(item.id)/external_ids?api_key=\(key)"),
              var id = ids.imdb_id else { status = "No IMDb ID found."; return }
        if item.isTV { id += ":\(season):\(episode)" }
        for line in addons.split(whereSeparator: \.isNewline) {
            let base = line.trimmingCharacters(in: .whitespaces)
                .replacingOccurrences(of: "stremio://", with: "https://")
                .replacingOccurrences(of: "/manifest.json", with: "")
            if let r: Streams = try? await get("\(base)/stream/\(type)/\(id).json") {
                streams += r.streams.filter { $0.url != nil }
            }
        }
        status = streams.isEmpty ? "No direct streams. Check your addons in Settings." : ""
    }
}

struct FilesView: View {
    @State var picking = false
    @State var video: Video?
    @State var link = ""
    var body: some View {
        NavigationStack {
            Form {
                Button("Open video file") { picking = true }
                TextField("Or paste a video URL", text: $link).textInputAutocapitalization(.never).autocorrectionDisabled()
                Button("Play URL") { if let u = URL(string: link) { video = Video(url: u) } }
            }
            .navigationTitle("Files")
            .fileImporter(isPresented: $picking, allowedContentTypes: [.item]) { result in
                if case .success(let u) = result {
                    _ = u.startAccessingSecurityScopedResource()
                    video = Video(url: u)
                }
            }
            .fullScreenCover(item: $video, onDismiss: { video?.url.stopAccessingSecurityScopedResource() }) { PlayerView(url: $0.url) }
        }
    }
}

struct SettingsView: View {
    @AppStorage("key") var key = ""
    @AppStorage("addons") var addons = ""
    var body: some View {
        NavigationStack {
            Form {
                Section("TMDB API key (v3)") { TextField("Key", text: $key) }
                Section("Stremio addon manifest URLs, one per line") { TextEditor(text: $addons).frame(height: 160) }
            }
            .textInputAutocapitalization(.never).autocorrectionDisabled()
            .navigationTitle("Settings")
        }
    }
}

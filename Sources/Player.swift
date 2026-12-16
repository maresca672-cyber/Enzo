import SwiftUI
import MobileVLCKit

struct Surface: UIViewRepresentable {
    let player: VLCMediaPlayer
    func makeUIView(context: Context) -> UIView {
        let v = UIView(); v.backgroundColor = .black
        player.drawable = v; player.play()
        return v
    }
    func updateUIView(_ v: UIView, context: Context) {}
}

struct PlayerView: View {
    let url: URL
    @Environment(\.dismiss) var dismiss
    @State var player = VLCMediaPlayer()
    @State var position = 0.0
    @State var dragging = false
    let timer = Timer.publish(every: 0.5, on: .main, in: .common).autoconnect()

    init(url: URL) {
        self.url = url
        let p = VLCMediaPlayer()
        p.media = VLCMedia(url: url)
        _player = State(initialValue: p)
    }
    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            Surface(player: player).ignoresSafeArea()
            VStack {
                HStack {
                    Button { dismiss() } label: { Image(systemName: "xmark") }
                    Spacer()
                    tracks("captions.bubble", player.videoSubTitlesNames, player.videoSubTitlesIndexes) { player.currentVideoSubTitleIndex = $0 }
                    tracks("waveform", player.audioTrackNames, player.audioTrackIndexes) { player.currentAudioTrackIndex = $0 }
                }
                Spacer()
                HStack(spacing: 40) {
                    Button { skip(-10000) } label: { Image(systemName: "gobackward.10") }
                    Button { player.isPlaying ? player.pause() : player.play() } label: { Image(systemName: "playpause.fill") }
                    Button { skip(10000) } label: { Image(systemName: "goforward.10") }
                }
                Slider(value: $position) { editing in
                    dragging = editing
                    if !editing { player.position = Float(position) }
                }
            }
            .font(.title2).tint(.white).padding()
        }
        .onReceive(timer) { _ in if !dragging { position = Double(player.position) } }
        .onDisappear { player.stop() }
    }
    func skip(_ ms: Int32) {
        player.time = VLCTime(int: max(0, player.time.intValue + ms))
    }
    func tracks(_ icon: String, _ names: [Any], _ ids: [Any], _ pick: @escaping (Int32) -> Void) -> some View {
        let list = Array(zip(names.compactMap { $0 as? String }, ids.compactMap { $0 as? NSNumber }))
        return Menu {
            ForEach(list, id: \.1) { name, id in Button(name) { pick(id.int32Value) } }
        } label: { Image(systemName: icon).padding(8) }
    }
}

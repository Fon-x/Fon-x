import SwiftUI
import PhotosUI
import AVFoundation

struct ChatDetailView: View {
    @ObservedObject var store: FonStore
    let username: String; let roomId: String; let roomTitle: String
    let partnerName: String?; let channel: ChannelItem?; let theme: FonThemeConfig

    @State private var textInput = ""; @State private var photoItem: PhotosPickerItem?
    @State private var showCam = false; @State private var showFile = false; @State private var showCall = false
    @State private var showGifts = false; @State private var reportMsg: ChatMsg?; @State private var profileModal: UserProfile?
    @State private var isRec = false; @State private var rec: AVAudioRecorder?; @State private var player: AVAudioPlayer?

    var isChannel: Bool { channel != nil }
    var msgs: [ChatMsg] { store.messages.filter { ($0.room ?? "general") == roomId && !store.blockedUsers.contains($0.sender) } }

    var body: some View {
        ZStack {
            LinearGradient(colors: [theme.topColor, theme.bottomColor], startPoint: .topLeading, endPoint: .bottomTrailing).ignoresSafeArea()
            VStack(spacing: 0) {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(spacing: 10) {
                            ForEach(msgs) { m in
                                let p = store.profiles[m.sender] ?? UserProfile(username: m.sender, bio: "", avatar: "👤", avatar_url: nil)
                                MsgRow(m: m, prof: p, isMe: m.sender == username, isCh: isChannel, theme: theme,
                                       onPlay: { playAudio($0) }, onProf: { profileModal = p },
                                       onRep: { reportMsg = m }, onBlock: { store.toggleBlock(m.sender) }).id(m.id)
                            }
                        }.padding()
                    }.onChange(of: msgs.count) { _ in if let id = msgs.last?.id { withAnimation { proxy.scrollTo(id, anchor: .bottom) } } }
                }
                if store.isUploading { ProgressView("Загрузка...").padding(8).background(.ultraThinMaterial).clipShape(Capsule()) }

                if let ch = channel, ch.owner != username {
                    Button(store.subscribedChannels.contains(ch.id) ? "Вы подписаны" : "Подписаться") { store.toggleSub(ch.id) }
                        .buttonStyle(.borderedProminent).tint(theme.accentColor).padding()
                } else if let p = partnerName, store.blockedUsers.contains(p) {
                    Button("Разблокировать \(p)") { store.toggleBlock(p) }.buttonStyle(.borderedProminent).tint(.red).padding()
                } else {
                    HStack(spacing: 8) {
                        Menu {
                            Button("Камера") { showCam = true }
                            Button("Файл") { showFile = true }
                            if partnerName != nil { Button("Подарок 🎁") { showGifts = true } }
                        } label: { Image(systemName: "paperclip").padding(10).background(.ultraThinMaterial).clipShape(Circle()) }

                        PhotosPicker(selection: $photoItem, matching: .any(of: [.images, .videos])) {
                            Image(systemName: "photo").padding(10).background(.ultraThinMaterial).clipShape(Circle())
                        }.onChange(of: photoItem) { item in Task { await sendGallery(item) } }

                        TextField(isRec ? "Запись..." : "Сообщение...", text: $textInput)
                            .padding(.horizontal, 12).padding(.vertical, 9).background(.ultraThinMaterial).clipShape(Capsule())

                        if textInput.trimmingCharacters(in: .whitespaces).isEmpty {
                            Image(systemName: "mic.fill").foregroundStyle(.white).padding(10)
                                .background(isRec ? .red : theme.accentColor).clipShape(Circle())
                                .gesture(DragGesture(minimumDistance: 0).onChanged { _ in if !isRec { startRec() } }.onEnded { _ in stopRec() })
                        } else {
                            Button { let t = textInput; textInput = ""; Task { await store.sendText(sender: username, text: t, room: roomId) } } label: {
                                Image(systemName: "arrow.up").foregroundStyle(.white).padding(10).background(theme.accentColor).clipShape(Circle())
                            }
                        }
                    }.padding(8).background(.ultraThinMaterial)
                }
            }
        }
        .navigationTitle(roomTitle).navigationBarTitleDisplayMode(.inline)
        .toolbar {
            HStack {
                if partnerName != nil { Button { showGifts = true } label: { Image(systemName: "gift.fill").foregroundStyle(.pink) } }
                if !isChannel { Button { showCall = true } label: { Image(systemName: "video.fill") } }
            }
        }
        .fullScreenCover(isPresented: $showCall) { CallScreenView(roomTitle: roomTitle, theme: theme) }
        .sheet(isPresented: $showGifts) { if let p = partnerName { GiftCatalogSheet(store: store, sender: username, recipient: p, roomId: roomId, theme: theme) } }
        .sheet(isPresented: $showCam) { CamView { d, v in Task { await store.uploadAndSend(sender: username, room: roomId, data: d, fileName: v ? "v.mov" : "p.jpg", mime: v ? "video/quicktime" : "image/jpeg", type: v ? "video" : "image", caption: v ? "Видео" : "Фото") } } }
        .fileImporter(isPresented: $showFile, allowedContentTypes: [.item]) { res in
            if case .success(let u) = res, u.startAccessingSecurityScopedResource(), let d = try? Data(contentsOf: u) {
                u.stopAccessingSecurityScopedResource()
                Task { await store.uploadAndSend(sender: username, room: roomId, data: d, fileName: u.lastPathComponent, mime: "application/octet-stream", type: "file", caption: u.lastPathComponent) }
            }
        }
        .sheet(item: $profileModal) { p in UserProfileModal(store: store, currentUser: username, user: p, roomId: roomId, theme: theme, onCall: { profileModal = nil; showCall = true }) }
        .alert("Жалоба на \(reportMsg?.sender ?? "")?", isPresented: Binding(get: { reportMsg != nil }, set: { if !$0 { reportMsg = nil } })) {
            Button("Спам", role: .destructive) { if let m = reportMsg { Task { await store.sendReport(reporter: username, target: m.sender, text: m.content, reason: "Спам"); reportMsg = nil } } }
            Button("Отмена", role: .cancel) {}
        }
    }

    func sendGallery(_ item: PhotosPickerItem?) async {
        guard let item, let d = try? await item.loadTransferable(type: Data.self) else { return }
        let v = item.supportedContentTypes.contains { $0.conforms(to: .movie) }
        await store.uploadAndSend(sender: username, room: roomId, data: d, fileName: v ? "v.mp4" : "p.jpg", mime: v ? "video/mp4" : "image/jpeg", type: v ? "video" : "image", caption: v ? "Видео" : "Фото")
    }
    func startRec() {
        try? AVAudioSession.sharedInstance().setCategory(.playAndRecord, mode: .default, options: .defaultToSpeaker)
        try? AVAudioSession.sharedInstance().setActive(true)
        rec = try? AVAudioRecorder(url: FileManager.default.temporaryDirectory.appendingPathComponent("v.m4a"), settings: [AVFormatIDKey: Int(kAudioFormatMPEG4AAC), AVSampleRateKey: 12000, AVNumberOfChannelsKey: 1])
        rec?.record(); isRec = true
    }
    func stopRec() {
        guard isRec else { return }; rec?.stop(); isRec = false
        if let d = try? Data(contentsOf: FileManager.default.temporaryDirectory.appendingPathComponent("v.m4a")) {
            Task { await store.uploadAndSend(sender: username, room: roomId, data: d, fileName: "v.m4a", mime: "audio/m4a", type: "voice", caption: "Голосовое") }
        }
    }
    func playAudio(_ s: String) {
        guard let u = URL(string: s) else { return }
        Task { if let (d, _) = try? await URLSession.shared.data(from: u) { player = try? AVAudioPlayer(data: d); player?.play() } }
    }
}

struct MsgRow: View {
    let m: ChatMsg; let prof: UserProfile; let isMe: Bool; let isCh: Bool; let theme: FonThemeConfig
    let onPlay: (String) -> Void; let onProf: () -> Void; let onRep: () -> Void; let onBlock: () -> Void
    var body: some View {
        HStack(alignment: .bottom, spacing: 8) {
            if isMe && !isCh { Spacer() }
            if !isMe && !isCh { Button(action: onProf) { AvatarView(profile: prof, size: 32) } }
            VStack(alignment: (isMe && !isCh) ? .trailing : .leading, spacing: 3) {
                if !isMe && !isCh { Text(m.sender).font(.caption.bold()).foregroundStyle(theme.accentColor) }
                Group {
                    if m.media_type == "image", let u = m.media_url, let url = URL(string: u) {
                        AsyncImage(url: url) { i in i.resizable().scaledToFill().frame(maxWidth: 220, maxHeight: 240).clipped() } placeholder: { ProgressView() }
                    } else if m.media_type == "voice", let u = m.media_url {
                        Button("▶️ Голосовое") { onPlay(u) }.padding(12)
                    } else if (m.media_type == "file" || m.media_type == "video"), let u = m.media_url, let url = URL(string: u) {
                        Link("📎 \(m.content)", destination: url).padding(12)
                    } else { Text(m.content).padding(.horizontal, 14).padding(.vertical, 10) }
                }
                .background((isMe && !isCh) ? AnyShapeStyle(theme.accentColor.opacity(0.85)) : AnyShapeStyle(.ultraThinMaterial))
                .foregroundStyle((isMe && !isCh) ? .white : (theme.isDark ? .white : .black))
                .clipShape(RoundedRectangle(cornerRadius: 16))
            }.contextMenu { if !isMe { Button("Жалоба", role: .destructive, action: onRep); Button("Блок", role: .destructive, action: onBlock) } }
            if !isMe || isCh { Spacer() }
        }
    }
}

struct CamView: UIViewControllerRepresentable {
    let done: (Data, Bool) -> Void
    @Environment(\.dismiss) var dismiss

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let p = UIImagePickerController()
        p.sourceType = .camera
        p.mediaTypes = ["public.image", "public.movie"]
        p.delegate = context.coordinator
        return p
    }
    func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) {}
    func makeCoordinator() -> Coord { Coord(self) }

    class Coord: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let p: CamView
        init(_ p: CamView) { self.p = p }
        func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey : Any]) {
            if let v = info[.mediaURL] as? URL, let d = try? Data(contentsOf: v) { p.done(d, true) }
            else if let i = info[.originalImage] as? UIImage, let d = i.jpegData(compressionQuality: 0.7) { p.done(d, false) }
            p.dismiss()
        }
    }
}

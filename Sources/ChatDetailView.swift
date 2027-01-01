import SwiftUI
import PhotosUI
import AVFoundation

struct ChatDetailView: View {
    @ObservedObject var store: FonStore
    let username: String
    let roomId: String
    let roomTitle: String
    let theme: FonTheme

    @State private var textInput = ""
    @State private var selectedPhotoItem: PhotosPickerItem?
    @State private var showCamera = false
    @State private var showFileImporter = false
    @State private var showCall = false
    @State private var reportMsg: ChatMsg?
    @State private var inspectedProfile: UserProfile?

    @State private var isRecording = false
    @State private var recorder: AVAudioRecorder?
    @State private var audioPlayer: AVAudioPlayer?
    @State private var playingId: Int?

    var roomMessages: [ChatMsg] {
        store.messages.filter { ($0.room ?? "general") == roomId }
    }

    var body: some View {
        ZStack {
            LinearGradient(colors: theme.gradient, startPoint: .topLeading, endPoint: .bottomTrailing).ignoresSafeArea()

            VStack(spacing: 0) {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(spacing: 12) {
                            ForEach(roomMessages) { msg in
                                let prof = store.profiles[msg.sender] ?? UserProfile(username: msg.sender, bio: "", avatar: "👤")
                                MessageCell(
                                    msg: msg,
                                    profile: prof,
                                    isMe: msg.sender == username,
                                    theme: theme,
                                    isPlaying: playingId == msg.id,
                                    onPlayAudio: { urlStr in playVoice(urlStr, id: msg.id ?? 0) },
                                    onTapProfile: { inspectedProfile = prof },
                                    onReport: { reportMsg = msg }
                                )
                                .id(msg.id)
                            }
                        }
                        .padding()
                    }
                    .onChange(of: roomMessages) { _ in
                        if let last = roomMessages.last?.id {
                            withAnimation { proxy.scrollTo(last, anchor: .bottom) }
                        }
                    }
                }

                if store.isUploading {
                    ProgressView("Отправка медиа...")
                        .padding(8)
                        .background(.ultraThinMaterial)
                        .clipShape(Capsule())
                }

                HStack(spacing: 8) {
                    Menu {
                        Button { showCamera = true } label: {
                            Label("Камера (Фото / Видео)", systemImage: "camera.fill")
                        }
                        Button { showFileImporter = true } label: {
                            Label("Файл", systemImage: "doc.fill")
                        }
                    } label: {
                        Image(systemName: "paperclip")
                            .font(.title3)
                            .padding(10)
                            .background(.ultraThinMaterial)
                            .clipShape(Circle())
                    }

                    PhotosPicker(selection: $selectedPhotoItem, matching: .any(of: [.images, .videos])) {
                        Image(systemName: "photo.on.rectangle")
                            .font(.title3)
                            .padding(10)
                            .background(.ultraThinMaterial)
                            .clipShape(Circle())
                    }
                    .onChange(of: selectedPhotoItem) { newItem in
                        Task { await handlePickedMedia(newItem) }
                    }

                    TextField(isRecording ? "Запись голоса..." : "Сообщение...", text: $textInput)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 10)
                        .background(.ultraThinMaterial)
                        .clipShape(Capsule())
                        .disabled(isRecording)

                    if textInput.trimmingCharacters(in: .whitespaces).isEmpty {
                        Image(systemName: isRecording ? "waveform.circle.fill" : "mic.fill")
                            .font(.title2)
                            .foregroundStyle(.white)
                            .padding(11)
                            .background(isRecording ? Color.red : theme.accent)
                            .clipShape(Circle())
                            .scaleEffect(isRecording ? 1.2 : 1.0)
                            .gesture(
                                DragGesture(minimumDistance: 0)
                                    .onChanged { _ in if !isRecording { startVoice() } }
                                    .onEnded { _ in stopAndSendVoice() }
                            )
                    } else {
                        Button {
                            let t = textInput
                            textInput = ""
                            Task { await store.sendText(sender: username, text: t, room: roomId) }
                        } label: {
                            Image(systemName: "paperplane.fill")
                                .foregroundStyle(.white)
                                .padding(11)
                                .background(theme.accent)
                                .clipShape(Circle())
                        }
                    }
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
                .background(.ultraThinMaterial)
            }
        }
        .navigationTitle(roomTitle)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { showCall = true } label: {
                    Image(systemName: "video.fill").foregroundStyle(theme.accent)
                }
            }
        }
        .fullScreenCover(isPresented: $showCall) {
            CallScreenView(roomTitle: roomTitle, theme: theme)
        }
        .sheet(isPresented: $showCamera) {
            CameraPicker { data, isVideo in
                let ext = isVideo ? "mov" : "jpg"
                let mime = isVideo ? "video/quicktime" : "image/jpeg"
                let type = isVideo ? "video" : "image"
                Task {
                    await store.uploadAndSend(sender: username, room: roomId, data: data, fileName: "cam.\(ext)", mime: mime, type: type, caption: isVideo ? "Видео с камеры" : "Фото с камеры")
                }
            }
        }
        .fileImporter(isPresented: $showFileImporter, allowedContentTypes: [.item]) { res in
            if case .success(let url) = res, url.startAccessingSecurityScopedResource() {
                defer { url.stopAccessingSecurityScopedResource() }
                if let data = try? Data(contentsOf: url) {
                    Task {
                        await store.uploadAndSend(sender: username, room: roomId, data: data, fileName: url.lastPathComponent, mime: "application/octet-stream", type: "file", caption: url.lastPathComponent)
                    }
                }
            }
        }
        .sheet(item: $inspectedProfile) { p in
            VStack(spacing: 16) {
                Text(p.avatar).font(.system(size: 64))
                Text(p.username).font(.title2.bold())
                Text(p.bio.isEmpty ? "Без описания" : p.bio).foregroundStyle(.secondary)
                Button("Позвонить") { inspectedProfile = nil; showCall = true }.buttonStyle(.borderedProminent)
            }.padding()
            .presentationDetents([.fraction(0.4)])
        }
        .alert("Пожаловаться на \(reportMsg?.sender ?? "")?", isPresented: Binding(get: { reportMsg != nil }, set: { if !$0 { reportMsg = nil } })) {
            Button("Спам", role: .destructive) { sendReport("Спам") }
            Button("Оскорбления", role: .destructive) { sendReport("Оскорбления") }
            Button("Отмена", role: .cancel) {}
        }
    }

    func sendReport(_ reason: String) {
        guard let m = reportMsg else { return }
        Task { await store.sendReport(reporter: username, target: m.sender, text: m.content, reason: reason); reportMsg = nil }
    }

    func handlePickedMedia(_ item: PhotosPickerItem?) async {
        guard let item, let data = try? await item.loadTransferable(type: Data.self) else { return }
        let isVideo = item.supportedContentTypes.contains(where: { $0.conforms(to: .movie) })
        let ext = isVideo ? "mp4" : "jpg"
        let mime = isVideo ? "video/mp4" : "image/jpeg"
        let type = isVideo ? "video" : "image"
        await store.uploadAndSend(sender: username, room: roomId, data: data, fileName: "gallery.\(ext)", mime: mime, type: type, caption: isVideo ? "Видео" : "Фото")
    }

    func startVoice() {
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playAndRecord, mode: .default, options: .defaultToSpeaker)
        try? session.setActive(true)
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("voice.m4a")
        let settings: [String: Any] = [
            AVFormatIDKey: Int(kAudioFormatMPEG4AAC),
            AVSampleRateKey: 12000,
            AVNumberOfChannelsKey: 1,
            AVEncoderAudioQualityKey: AVAudioQuality.high.rawValue
        ]
        recorder = try? AVAudioRecorder(url: url, settings: settings)
        recorder?.record()
        isRecording = true
    }

    func stopAndSendVoice() {
        guard isRecording else { return }
        recorder?.stop()
        isRecording = false
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("voice.m4a")
        if let data = try? Data(contentsOf: url) {
            Task {
                await store.uploadAndSend(sender: username, room: roomId, data: data, fileName: "voice.m4a", mime: "audio/m4a", type: "voice", caption: "Голосовое сообщение")
            }
        }
    }

    func playVoice(_ urlStr: String, id: Int) {
        guard let url = URL(string: urlStr) else { return }
        Task {
            if let (data, _) = try? await URLSession.shared.data(from: url) {
                try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .default)
                audioPlayer = try? AVAudioPlayer(data: data)
                audioPlayer?.play()
                playingId = id
            }
        }
    }
}

struct MessageCell: View {
    let msg: ChatMsg
    let profile: UserProfile
    let isMe: Bool
    let theme: FonTheme
    let isPlaying: Bool
    let onPlayAudio: (String) -> Void
    let onTapProfile: () -> Void
    let onReport: () -> Void

    var body: some View {
        HStack(alignment: .bottom, spacing: 8) {
            if isMe { Spacer() }
            if !isMe {
                Button(action: onTapProfile) {
                    Text(profile.avatar).frame(width: 34, height: 34).background(.ultraThinMaterial).clipShape(Circle())
                }
            }
            VStack(alignment: isMe ? .trailing : .leading, spacing: 4) {
                if !isMe { Text(msg.sender).font(.caption.bold()).foregroundStyle(theme.accent) }

                Group {
                    if msg.media_type == "image", let u = msg.media_url, let url = URL(string: u) {
                        AsyncImage(url: url) { img in
                            img.resizable().scaledToFill().frame(maxWidth: 220, maxHeight: 240).clipped()
                        } placeholder: { ProgressView().frame(width: 140, height: 140) }
                    } else if msg.media_type == "voice", let u = msg.media_url {
                        Button { onPlayAudio(u) } label: {
                            HStack(spacing: 8) {
                                Image(systemName: isPlaying ? "speaker.wave.3.fill" : "play.fill")
                                Text("Голосовое сообщение").font(.subheadline.bold())
                            }
                            .padding(.horizontal, 14).padding(.vertical, 10)
                        }
                    } else if (msg.media_type == "file" || msg.media_type == "video"), let u = msg.media_url, let url = URL(string: u) {
                        Link(destination: url) {
                            HStack(spacing: 8) {
                                Image(systemName: msg.media_type == "video" ? "play.rectangle.fill" : "doc.fill")
                                Text(msg.content).lineLimit(1)
                            }
                            .padding(.horizontal, 14).padding(.vertical, 10)
                        }
                    } else {
                        Text(msg.content).padding(.horizontal, 14).padding(.vertical, 10)
                    }
                }
                .background(isMe ? AnyShapeStyle(theme.accent.opacity(0.8)) : AnyShapeStyle(.ultraThinMaterial))
                .foregroundStyle(isMe ? .white : (theme.isDark ? .white : .black))
                .clipShape(RoundedRectangle(cornerRadius: 18))
                .overlay(RoundedRectangle(cornerRadius: 18).stroke(.white.opacity(0.35), lineWidth: 1))
            }
            .contextMenu {
                if !isMe {
                    Button("Пожаловаться", role: .destructive, action: onReport)
                    Button("Профиль", action: onTapProfile)
                }
            }
            if !isMe { Spacer() }
        }
    }
}

struct CameraPicker: UIViewControllerRepresentable {
    let onFinish: (Data, Bool) -> Void
    @Environment(\.dismiss) var dismiss

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.mediaTypes = ["public.image", "public.movie"]
        picker.delegate = context.coordinator
        return picker
    }
    func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) {}
    func makeCoordinator() -> Coordinator { Coordinator(self) }

    class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let parent: CameraPicker
        init(_ p: CameraPicker) { parent = p }
        func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey : Any]) {
            if let vidURL = info[.mediaURL] as? URL, let data = try? Data(contentsOf: vidURL) {
                parent.onFinish(data, true)
            } else if let img = info[.originalImage] as? UIImage, let data = img.jpegData(compressionQuality: 0.7) {
                parent.onFinish(data, false)
            }
            parent.dismiss()
        }
    }
}
// END OF FILE

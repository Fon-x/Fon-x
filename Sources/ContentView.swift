import SwiftUI
import AVFoundation

enum FonTheme: String, CaseIterable, Identifiable {
    case night = "Ночь (ТГ)"
    case day = "Классика"
    case emerald = "Изумруд"
    case neon = "Закат Неон"
    var id: String { rawValue }
    
    var gradient: [Color] {
        switch self {
        case .night: return [Color(red: 0.06, green: 0.09, blue: 0.18), Color(red: 0.11, green: 0.18, blue: 0.34)]
        case .day: return [Color(red: 0.85, green: 0.92, blue: 0.99), Color(red: 0.95, green: 0.97, blue: 1.0)]
        case .emerald: return [Color(red: 0.04, green: 0.18, blue: 0.15), Color(red: 0.08, green: 0.32, blue: 0.25)]
        case .neon: return [Color(red: 0.18, green: 0.05, blue: 0.25), Color(red: 0.38, green: 0.10, blue: 0.35)]
        }
    }
    var accent: Color {
        switch self {
        case .night: return .cyan
        case .day: return .blue
        case .emerald: return .mint
        case .neon: return .pink
        }
    }
    var isDark: Bool { self != .day }
}

struct ContentView: View {
    @StateObject private var chat = ChatManager()
    @AppStorage("username") private var username = ""
    @AppStorage("selectedTheme") private var selectedThemeRaw = FonTheme.night.rawValue
    @State private var nameInput = ""
    @State private var messageText = ""
    @State private var showThemes = false
    @State private var showMyProfile = false
    @State private var showCallScreen = false
    @State private var inspectedUser: UserProfile?
    @State private var reportTarget: Message?
    @State private var showReports = false
    
    var theme: FonTheme { FonTheme(rawValue: selectedThemeRaw) ?? .night }
    
    var body: some View {
        ZStack {
            LinearGradient(colors: theme.gradient, startPoint: .topLeading, endPoint: .bottomTrailing).ignoresSafeArea()
            if username.isEmpty {
                VStack(spacing: 20) {
                    Text("Fon-x").font(.system(size: 42, weight: .heavy, design: .rounded))
                    TextField("Придумай ник...", text: $nameInput)
                        .padding().background(.ultraThinMaterial).clipShape(RoundedRectangle(cornerRadius: 16)).padding(.horizontal, 32)
                    Button("Войти в Fon-x") {
                        let clean = nameInput.trimmingCharacters(in: .whitespaces)
                        if !clean.isEmpty {
                            username = clean
                            Task { await chat.saveProfile(username: clean, bio: "В сети", avatar: "😎") }
                        }
                    }
                    .buttonStyle(.borderedProminent).tint(theme.accent)
                }
            } else {
                NavigationStack {
                    VStack(spacing: 0) {
                        ScrollViewReader { proxy in
                            ScrollView {
                                LazyVStack(spacing: 12) {
                                    ForEach(chat.messages) { msg in
                                        let p = chat.profiles[msg.sender] ?? UserProfile(username: msg.sender, bio: "", avatar: "👤")
                                        BubbleItem(msg: msg, profile: p, isMe: msg.sender == username, theme: theme,
                                                   onProfile: { inspectedUser = p }, onReport: { reportTarget = msg })
                                        .id(msg.id)
                                    }
                                }
                                .padding()
                            }
                            .onChange(of: chat.messages) { _ in
                                if let last = chat.messages.last?.id { withAnimation { proxy.scrollTo(last, anchor: .bottom) } }
                            }
                        }
                        HStack(spacing: 10) {
                            TextField("Сообщение...", text: $messageText)
                                .padding(.horizontal, 14).padding(.vertical, 10).background(.ultraThinMaterial).clipShape(Capsule())
                            Button {
                                let t = messageText; messageText = ""
                                Task { await chat.sendMessage(sender: username, text: t) }
                            } label: {
                                Image(systemName: "paperplane.fill").foregroundStyle(.white).padding(12).background(theme.accent).clipShape(Circle())
                            }
                            .disabled(messageText.trimmingCharacters(in: .whitespaces).isEmpty)
                        }
                        .padding().background(.ultraThinMaterial)
                    }
                    .navigationTitle("Fon-x")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .topBarLeading) {
                            Button("\(chat.profiles[username]?.avatar ?? "😎") \(username)") { showMyProfile = true }.bold()
                        }
                        ToolbarItem(placement: .topBarTrailing) {
                            HStack(spacing: 14) {
                                Button { showCallScreen = true } label: { Image(systemName: "video.fill") }
                                Button { Task { await chat.loadReports() }; showReports = true } label: { Image(systemName: "exclamationmark.shield.fill") }
                                Button { showThemes = true } label: { Image(systemName: "paintpalette.fill") }
                            }
                        }
                    }
                    .onAppear { chat.startPolling() }
                    .onDisappear { chat.stopPolling() }
                    .fullScreenCover(isPresented: $showCallScreen) { CallScreen(theme: theme) }
                    .sheet(isPresented: $showThemes) { ThemesModal(selected: $selectedThemeRaw) }
                    .sheet(isPresented: $showMyProfile) { MyProfileModal(chat: chat, username: $username) }
                    .sheet(item: $inspectedUser) { u in
                        UserModal(user: u, onCall: { inspectedUser = nil; showCallScreen = true },
                                  onReport: { reportTarget = Message(id: nil, sender: u.username, content: "[Профиль]", created_at: nil) })
                    }
                    .alert("Пожаловаться на \(reportTarget?.sender ?? "")?", isPresented: Binding(get: { reportTarget != nil }, set: { if !$0 { reportTarget = nil } })) {
                        Button("Спам", role: .destructive) { sendRep("Спам") }
                        Button("Оскорбления", role: .destructive) { sendRep("Оскорбления") }
                        Button("Отмена", role: .cancel) {}
                    }
                    .sheet(isPresented: $showReports) { ReportsModal(chat: chat) }
                }
            }
        }
        .preferredColorScheme(theme.isDark ? .dark : .light)
    }
    
    func sendRep(_ r: String) {
        guard let m = reportTarget else { return }
        Task { await chat.sendReport(reporter: username, reportedUser: m.sender, messageText: m.content, reason: r); reportTarget = nil }
    }
}

struct BubbleItem: View {
    let msg: Message; let profile: UserProfile; let isMe: Bool; let theme: FonTheme
    let onProfile: () -> Void; let onReport: () -> Void
    var body: some View {
        HStack(alignment: .bottom, spacing: 8) {
            if isMe { Spacer() }
            if !isMe {
                Button(action: onProfile) {
                    Text(profile.avatar).frame(width: 34, height: 34).background(.ultraThinMaterial).clipShape(Circle())
                }
            }
            VStack(alignment: isMe ? .trailing : .leading, spacing: 4) {
                if !isMe { Text(msg.sender).font(.caption.bold()).foregroundStyle(theme.accent) }
                Text(msg.content)
                    .padding(.horizontal, 14).padding(.vertical, 10)
                    .background(isMe ? AnyShapeStyle(theme.accent.opacity(0.8)) : AnyShapeStyle(.ultraThinMaterial))
                    .foregroundStyle(isMe ? .white : (theme.isDark ? .white : .black))
                    .clipShape(RoundedRectangle(cornerRadius: 18))
                    .overlay(RoundedRectangle(cornerRadius: 18).stroke(.white.opacity(0.35), lineWidth: 1))
            }
            .contextMenu {
                if !isMe {
                    Button("Пожаловаться", role: .destructive, action: onReport)
                    Button("Профиль", action: onProfile)
                }
            }
            if !isMe { Spacer() }
        }
    }
}

struct CallScreen: View {
    let theme: FonTheme
    @Environment(\.dismiss) var dismiss
    @State private var isLoud = true
    @State private var camOn = true
    @State private var muted = false
    var body: some View {
        ZStack {
            LinearGradient(colors: theme.gradient, startPoint: .top, endPoint: .bottom).ignoresSafeArea()
            VStack(spacing: 24) {
                Spacer()
                RoundedRectangle(cornerRadius: 28).fill(.ultraThinMaterial).frame(width: 240, height: 300)
                    .overlay(VStack(spacing: 12) {
                        Image(systemName: camOn ? "video.fill" : "video.slash.fill").font(.system(size: 50))
                        Text(camOn ? "Камера включена" : "Камера выключена").font(.headline)
                    })
                Text(isLoud ? "Звук: Громко" : "Звук: Тихо")
                    .padding(.horizontal, 16).padding(.vertical, 8).background(.ultraThinMaterial).clipShape(Capsule())
                Spacer()
                HStack(spacing: 18) {
                    Button {
                        isLoud.toggle()
                        let s = AVAudioSession.sharedInstance()
                        try? s.setCategory(.playAndRecord, mode: .voiceChat)
                        try? s.overrideOutputAudioPort(isLoud ? .speaker : .none)
                    } label: {
                        VStack {
                            Image(systemName: isLoud ? "speaker.wave.3.fill" : "ear.fill")
                                .frame(width: 56, height: 56).background(theme.accent).foregroundStyle(.white).clipShape(Circle())
                            Text(isLoud ? "Громко" : "Тихо").font(.caption2)
                        }
                    }
                    Button { camOn.toggle() } label: {
                        VStack {
                            Image(systemName: camOn ? "video.fill" : "video.slash.fill")
                                .frame(width: 56, height: 56).background(camOn ? theme.accent : .gray).foregroundStyle(.white).clipShape(Circle())
                            Text("Камера").font(.caption2)
                        }
                    }
                    Button { muted.toggle() } label: {
                        VStack {
                            Image(systemName: muted ? "mic.slash.fill" : "mic.fill")
                                .frame(width: 56, height: 56).background(muted ? .gray : theme.accent).foregroundStyle(.white).clipShape(Circle())
                            Text("Микрофон").font(.caption2)
                        }
                    }
                    Button { dismiss() } label: {
                        VStack {
                            Image(systemName: "phone.down.fill")
                                .frame(width: 56, height: 56).background(.red).foregroundStyle(.white).clipShape(Circle())
                            Text("Сброс").font(.caption2)
                        }
                    }
                }
                .padding().background(.ultraThinMaterial).clipShape(RoundedRectangle(cornerRadius: 28))
            }
        }
    }
}

struct ThemesModal: View {
    @Binding var selected: String
    @Environment(\.dismiss) var dismiss
    var body: some View {
        NavigationStack {
            List(FonTheme.allCases) { t in
                Button { selected = t.rawValue; dismiss() } label: {
                    HStack { Text(t.rawValue); Spacer(); if selected == t.rawValue { Image(systemName: "checkmark") } }
                }
            }.navigationTitle("Темы")
        }
    }
}

struct MyProfileModal: View {
    @ObservedObject var chat: ChatManager
    @Binding var username: String
    @State private var bio = ""; @State private var avatar = "😎"
    @Environment(\.dismiss) var dismiss
    let avatars = ["😎", "🚀", "🦊", "👾", "🔥", "💎", "🐱", "🤖"]
    var body: some View {
        NavigationStack {
            Form {
                Section("Аватар") {
                    HStack { ForEach(avatars, id: .self) { a in Button(a) { avatar = a }.font(.title).padding(4) } }
                }
                Section("О себе") { TextField("Статус...", text: $bio) }
                Button("Сохранить") { Task { await chat.saveProfile(username: username, bio: bio, avatar: avatar); dismiss() } }
                Button("Выйти", role: .destructive) { username = ""; dismiss() }
            }
            .navigationTitle(username)
            .onAppear { if let p = chat.profiles[username] { bio = p.bio; avatar = p.avatar } }
        }
    }
}

struct UserModal: View {
    let user: UserProfile; let onCall: () -> Void; let onReport: () -> Void
    @Environment(\.dismiss) var dismiss
    var body: some View {
        VStack(spacing: 16) {
            Text(user.avatar).font(.system(size: 60))
            Text(user.username).font(.title2.bold())
            Text(user.bio).foregroundStyle(.secondary)
            HStack {
                Button("Позвонить", action: onCall).buttonStyle(.borderedProminent)
                Button("Жалоба", role: .destructive) { dismiss(); onReport() }.buttonStyle(.bordered)
            }
        }.padding()
    }
}

struct ReportsModal: View {
    @ObservedObject var chat: ChatManager
    var body: some View {
        NavigationStack {
            List(chat.reports) { r in
                VStack(alignment: .leading) {
                    Text("\(r.reported_user) (\(r.reason))").bold()
                    Text(r.message_text)
                    Text("От: \(r.reporter)").font(.caption).foregroundStyle(.secondary)
                }
            }.navigationTitle("Жалобы")
        }
    }
}
// END OF FILE

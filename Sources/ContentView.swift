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
    @StateObject private var store = FonStore()
    @AppStorage("fonx_user") private var username = ""
    @AppStorage("fonx_theme") private var themeRaw = FonTheme.night.rawValue

    @State private var nickInput = ""
    @State private var newChatPartner = ""
    @State private var showNewChatAlert = false
    @State private var showCallScreen = false
    @State private var bioInput = ""
    @State private var avatarInput = "😎"

    var theme: FonTheme { FonTheme(rawValue: themeRaw) ?? .night }

    var chatRooms: [(id: String, title: String, avatar: String, lastMsg: String)] {
        var rooms: [(String, String, String, String)] = []
        let genMsgs = store.messages.filter { ($0.room ?? "general") == "general" }
        rooms.append(("general", "Общий чат Fon-x", "🌐", genMsgs.last?.content ?? "Напиши первым!"))

        var partners = Set<String>()
        for m in store.messages {
            let r = m.room ?? "general"
            if r.hasPrefix("dm_") {
                let parts = r.replacingOccurrences(of: "dm_", with: "").split(separator: "_").map(String.init)
                if parts.contains(username), let other = parts.first(where: { $0 != username }) {
                    partners.insert(other)
                }
            }
        }
        for p in partners.sorted() {
            let rid = makeRoomId(username, p)
            let last = store.messages.filter { $0.room == rid }.last?.content ?? "Личный чат"
            let av = store.profiles[p]?.avatar ?? "👤"
            rooms.append((rid, p, av, last))
        }
        return rooms
    }

    func makeRoomId(_ a: String, _ b: String) -> String {
        let sorted = [a, b].sorted()
        return "dm_\(sorted[0])_\(sorted[1])"
    }

    var body: some View {
        ZStack {
            LinearGradient(colors: theme.gradient, startPoint: .topLeading, endPoint: .bottomTrailing).ignoresSafeArea()

            if username.isEmpty {
                VStack(spacing: 20) {
                    Text("Fon-x")
                        .font(.system(size: 44, weight: .heavy, design: .rounded))
                        .foregroundStyle(theme.isDark ? .white : .black)
                    TextField("Придумай свой ник...", text: $nickInput)
                        .padding().background(.ultraThinMaterial).clipShape(RoundedRectangle(cornerRadius: 16)).padding(.horizontal, 36)
                    Button("Войти в Fon-x") {
                        let clean = nickInput.trimmingCharacters(in: .whitespaces)
                        if !clean.isEmpty {
                            username = clean
                            Task { await store.saveProfile(username: clean, bio: "В сети", avatar: "😎") }
                        }
                    }
                    .buttonStyle(.borderedProminent).tint(theme.accent)
                }
            } else {
                TabView {
                    NavigationStack {
                        List {
                            ForEach(chatRooms, id: \.id) { item in
                                NavigationLink {
                                    ChatDetailView(store: store, username: username, roomId: item.id, roomTitle: item.title, theme: theme)
                                } label: {
                                    HStack(spacing: 14) {
                                        Text(item.avatar)
                                            .font(.title2)
                                            .frame(width: 48, height: 48)
                                            .background(.ultraThinMaterial)
                                            .clipShape(Circle())
                                        VStack(alignment: .leading, spacing: 4) {
                                            Text(item.title).font(.headline)
                                            Text(item.lastMsg).font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
                                        }
                                    }
                                    .padding(.vertical, 4)
                                }
                            }
                        }
                        .scrollContentBackground(.hidden)
                        .background(LinearGradient(colors: theme.gradient, startPoint: .topLeading, endPoint: .bottomTrailing).ignoresSafeArea())
                        .navigationTitle("Чаты")
                        .toolbar {
                            Button { showNewChatAlert = true } label: {
                                Image(systemName: "square.and.pencil")
                            }
                        }
                        .alert("Новый личный чат", isPresented: $showNewChatAlert) {
                            TextField("Введи ник друга...", text: $newChatPartner)
                            Button("Создать") {
                                let p = newChatPartner.trimmingCharacters(in: .whitespaces)
                                if !p.isEmpty && p != username {
                                    let rid = makeRoomId(username, p)
                                    Task { await store.sendText(sender: username, text: "Привет! 👋", room: rid) }
                                }
                                newChatPartner = ""
                            }
                            Button("Отмена", role: .cancel) {}
                        }
                    }
                    .tabItem { Label("Чаты", systemImage: "bubble.left.and.bubble.right.fill") }
                    NavigationStack {
                        VStack(spacing: 24) {
                            Image(systemName: "video.circle.fill")
                                .font(.system(size: 80))
                                .foregroundStyle(theme.accent)
                            Text("Звонки Fon-x").font(.title.bold())
                            Text("Видеосвязь с переключением режима «Громко / Тихо» как в MAX")
                                .multilineTextAlignment(.center)
                                .foregroundStyle(.secondary)
                                .padding(.horizontal)
                            Button {
                                showCallScreen = true
                            } label: {
                                Label("Начать видеозвонок", systemImage: "video.fill")
                                    .font(.headline)
                                    .padding()
                                    .frame(maxWidth: .infinity)
                                    .background(theme.accent)
                                    .foregroundStyle(.white)
                                    .clipShape(RoundedRectangle(cornerRadius: 16))
                            }
                            .padding(.horizontal, 40)
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(LinearGradient(colors: theme.gradient, startPoint: .topLeading, endPoint: .bottomTrailing).ignoresSafeArea())
                        .navigationTitle("Звонки")
                    }
                    .tabItem { Label("Звонки", systemImage: "phone.fill") }

                    NavigationStack {
                        Form {
                            Section("Мой профиль (\(username))") {
                                HStack {
                                    ForEach(["😎", "🚀", "🦊", "👾", "🔥", "💎", "🐱", "🤖"], id: \.self) { av in
                                        Button(av) { avatarInput = av }
                                            .font(.title2)
                                            .padding(6)
                                            .background(avatarInput == av ? theme.accent.opacity(0.3) : .clear)
                                            .clipShape(Circle())
                                    }
                                }
                                TextField("Статус о себе...", text: $bioInput)
                                Button("Сохранить профиль") {
                                    Task { await store.saveProfile(username: username, bio: bioInput, avatar: avatarInput) }
                                }
                            }

                            Section("Оформление (Темы ТГ)") {
                                Picker("Тема", selection: $themeRaw) {
                                    ForEach(FonTheme.allCases) { t in
                                        Text(t.rawValue).tag(t.rawValue)
                                    }
                                }
                            }

                            Section("Модерация") {
                                NavigationLink("Жалобы (\(store.reports.count))") {
                                    List(store.reports) { r in
                                        VStack(alignment: .leading) {
                                            Text("\(r.reported_user) • \(r.reason)").bold()
                                            Text(r.message_text)
                                            Text("От: \(r.reporter)").font(.caption).foregroundStyle(.secondary)
                                        }
                                    }
                                    .navigationTitle("Жалобы")
                                    .onAppear { Task { await store.fetchReports() } }
                                }
                            }

                            Section {
                                Button("Выйти из аккаунта", role: .destructive) { username = "" }
                            }
                        }
                        .navigationTitle("Профиль")
                        .onAppear {
                            if let p = store.profiles[username] {
                                bioInput = p.bio
                                avatarInput = p.avatar
                            }
                        }
                    }
                    .tabItem { Label("Профиль", systemImage: "person.crop.circle.fill") }
                }
                .tint(theme.accent)
                .fullScreenCover(isPresented: $showCallScreen) {
                    CallScreenView(roomTitle: "Общий звонок Fon-x", theme: theme)
                }
                .onAppear { store.startPolling() }
                .onDisappear { store.stopPolling() }
            }
        }
        .preferredColorScheme(theme.isDark ? .dark : .light)
    }
}

struct CallScreenView: View {
    let roomTitle: String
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
                RoundedRectangle(cornerRadius: 28)
                    .fill(.ultraThinMaterial)
                    .frame(width: 240, height: 310)
                    .overlay(
                        VStack(spacing: 12) {
                            Image(systemName: camOn ? "video.fill" : "video.slash.fill").font(.system(size: 54))
                            Text(camOn ? "Камера включена" : "Камера выключена").font(.headline)
                            Text(roomTitle).font(.caption).foregroundStyle(.secondary)
                        }
                    )
                Text(isLoud ? "Звук: Громко" : "Звук: Тихо")
                    .padding(.horizontal, 16).padding(.vertical, 8).background(.ultraThinMaterial).clipShape(Capsule())
                Spacer()
                HStack(spacing: 10) {
                    Button {
                        isLoud.toggle()
                        let s = AVAudioSession.sharedInstance()
                        try? s.setCategory(.playAndRecord, mode: .voiceChat)
                        try? s.overrideOutputAudioPort(isLoud ? .speaker : .none)
                    } label: {
                        VStack(spacing: 6) {
                            Image(systemName: isLoud ? "speaker.wave.3.fill" : "ear.fill")
                                .frame(width: 50, height: 50).background(theme.accent).foregroundStyle(.white).clipShape(Circle())
                            Text(isLoud ? "Громко" : "Тихо").font(.caption2).lineLimit(1)
                        }
                        .frame(maxWidth: .infinity)
                    }
                    Button { camOn.toggle() } label: {
                        VStack(spacing: 6) {
                            Image(systemName: camOn ? "video.fill" : "video.slash.fill")
                                .frame(width: 50, height: 50).background(camOn ? theme.accent : .gray).foregroundStyle(.white).clipShape(Circle())
                            Text("Камера").font(.caption2).lineLimit(1)
                        }
                        .frame(maxWidth: .infinity)
                    }
                    Button { muted.toggle() } label: {
                        VStack(spacing: 6) {
                            Image(systemName: muted ? "mic.slash.fill" : "mic.fill")
                                .frame(width: 50, height: 50).background(muted ? .gray : theme.accent).foregroundStyle(.white).clipShape(Circle())
                            Text("Микрофон").font(.caption2).lineLimit(1).minimumScaleFactor(0.8)
                        }
                        .frame(maxWidth: .infinity)
                    }
                    Button { dismiss() } label: {
                        VStack(spacing: 6) {
                            Image(systemName: "phone.down.fill")
                                .frame(width: 50, height: 50).background(.red).foregroundStyle(.white).clipShape(Circle())
                            Text("Сброс").font(.caption2).lineLimit(1)
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
                .padding(.vertical, 14)
                .padding(.horizontal, 10)
                .background(.ultraThinMaterial)
                .clipShape(RoundedRectangle(cornerRadius: 28))
                .padding(.horizontal, 16)
            }
        }
    }
}
// END OF FILE

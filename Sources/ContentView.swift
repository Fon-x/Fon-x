import SwiftUI
import PhotosUI

struct ContentView: View {
    @StateObject private var store = FonStore()
    @AppStorage("fonx_user") private var username = ""
    @AppStorage("fonx_top") private var topHex = "#0F172A"
    @AppStorage("fonx_bot") private var botHex = "#1E293B"
    @AppStorage("fonx_acc") private var accHex = "#06B6D4"
    @AppStorage("fonx_glass") private var glass = 0.85
    @AppStorage("fonx_dark") private var isDark = true

    @State private var nick = ""; @State private var dmNick = ""; @State private var chTitle = ""; @State private var chBio = ""
    @State private var storyText = ""; @State private var storyPhoto: PhotosPickerItem?; @State private var avatarPhoto: PhotosPickerItem?
    @State private var showDM = false; @State private var showCh = false; @State private var showStory = false; @State private var viewStory: StoryItem?
    @State private var bioInput = ""

    var theme: FonThemeConfig {
        FonThemeConfig(topColor: Color(hex: topHex) ?? .black, bottomColor: Color(hex: botHex) ?? .blue, accentColor: Color(hex: accHex) ?? .cyan, glassOpacity: glass, isDark: isDark)
    }
    func room(_ a: String, _ b: String) -> String { let s = [a, b].sorted(); return "dm_\(s[0])_\(s[1])" }

    var body: some View {
        ZStack {
            LinearGradient(colors: [theme.topColor, theme.bottomColor], startPoint: .topLeading, endPoint: .bottomTrailing).ignoresSafeArea()
            if username.isEmpty {
                VStack(spacing: 20) {
                    Text("Fon-x").font(.system(size: 44, weight: .heavy, design: .rounded))
                    TextField("Твой ник...", text: $nick).padding().background(.ultraThinMaterial).clipShape(RoundedRectangle(cornerRadius: 16)).padding(.horizontal, 36)
                    Button("Войти") {
                        let c = nick.trimmingCharacters(in: .whitespaces)
                        if !c.isEmpty { username = c; Task { await store.saveProfile(username: c, bio: "В сети", avatar: "😎", avatarUrl: nil) } }
                    }.buttonStyle(.borderedProminent).tint(theme.accentColor)
                }
            } else {
                TabView {
                    NavigationStack {
                        List(store.profiles.values.filter { $0.username != username }.sorted { $0.username < $1.username }) { u in
                            NavigationLink { ChatDetailView(store: store, username: username, roomId: room(username, u.username), roomTitle: u.username, partnerName: u.username, channel: nil, theme: theme) } label: {
                                HStack { AvatarView(profile: u, size: 42); VStack(alignment: .leading) { Text(u.username).bold(); Text(u.bio).font(.caption).foregroundStyle(.secondary) } }
                            }
                        }.scrollContentBackground(.hidden).navigationTitle("Контакты")
                    }.tabItem { Label("Контакты", systemImage: "person.2.fill") }

                    NavigationStack {
                        List {
                            Section {
                                ScrollView(.horizontal, showsIndicators: false) {
                                    HStack(spacing: 12) {
                                        Button { showStory = true } label: {
                                            VStack { Image(systemName: "plus.circle.fill").font(.largeTitle).frame(width: 54, height: 54).background(.ultraThinMaterial).clipShape(Circle()); Text("История").font(.caption2) }
                                        }
                                        ForEach(store.stories) { s in
                                            Button { viewStory = s } label: {
                                                VStack {
                                                    AvatarView(profile: store.profiles[s.author] ?? UserProfile(username: s.author, bio: "", avatar: "👤", avatar_url: nil), size: 54)
                                                        .padding(2).overlay(Circle().stroke(theme.accentColor, lineWidth: 2))
                                                    Text(s.author).font(.caption2).lineLimit(1).frame(width: 58)
                                                }
                                            }
                                        }
                                    }
                                }
                            }.listRowBackground(Color.clear)

                            NavigationLink { ChatDetailView(store: store, username: username, roomId: "saved_\(username)", roomTitle: "Избранное", partnerName: nil, channel: nil, theme: theme) } label: {
                                Label("Избранное", systemImage: "bookmark.fill").font(.headline)
                            }
                            NavigationLink { ChatDetailView(store: store, username: username, roomId: "general", roomTitle: "Общий чат Fon-x", partnerName: nil, channel: nil, theme: theme) } label: {
                                Label("Общий чат Fon-x", systemImage: "globe").font(.headline)
                            }

                            if !store.channels.isEmpty {
                                Section("Каналы") {
                                    ForEach(store.channels) { ch in
                                        NavigationLink { ChatDetailView(store: store, username: username, roomId: ch.id, roomTitle: ch.title, partnerName: nil, channel: ch, theme: theme) } label: {
                                            Text("\(ch.avatar) \(ch.title)").bold()
                                        }
                                    }
                                }
                            }

                            Section("Диалоги") {
                                ForEach(store.profiles.values.filter { $0.username != username && !store.blockedUsers.contains($0.username) }) { p in
                                    let rid = room(username, p.username)
                                    let msgs = store.messages.filter { $0.room == rid }
                                    if !msgs.isEmpty {
                                        NavigationLink { ChatDetailView(store: store, username: username, roomId: rid, roomTitle: p.username, partnerName: p.username, channel: nil, theme: theme) } label: {
                                            HStack { AvatarView(profile: p, size: 44); VStack(alignment: .leading) { Text(p.username).bold(); Text(msgs.last?.content ?? "").font(.caption).foregroundStyle(.secondary).lineLimit(1) } }
                                        }
                                    }
                                }
                            }
                        }
                        .scrollContentBackground(.hidden).navigationTitle("Чаты")
                        .toolbar {
                            Menu {
                                Button("Написать по нику") { showDM = true }
                                Button("Создать канал") { showCh = true }
                            } label: { Image(systemName: "square.and.pencil") }
                        }
                        .alert("Новый чат", isPresented: $showDM) {
                            TextField("Ник...", text: $dmNick)
                            Button("Создать") { if !dmNick.isEmpty { Task { await store.sendText(sender: username, text: "Привет! 👋", room: room(username, dmNick)); dmNick = "" } } }
                            Button("Отмена", role: .cancel) {}
                        }
                        .sheet(isPresented: $showCh) {
                            NavigationStack {
                                Form {
                                    TextField("Название канала", text: $chTitle); TextField("Описание", text: $chBio)
                                    Button("Создать") { if !chTitle.isEmpty { Task { await store.createChannel(title: chTitle, owner: username, avatar: "📢", bio: chBio); chTitle = ""; chBio = ""; showCh = false } } }
                                }.navigationTitle("Новый канал")
                            }.presentationDetents([.medium])
                        }
                        .sheet(isPresented: $showStory) {
                            NavigationStack {
                                Form {
                                    TextField("Текст истории...", text: $storyText)
                                    PhotosPicker("Выбрать фото", selection: $storyPhoto, matching: .images)
                                    Button("Опубликовать") {
                                        Task {
                                            var u: String? = nil
                                            if let i = storyPhoto, let d = try? await i.loadTransferable(type: Data.self) { u = await store.uploadFile(data: d, fileName: "st.jpg", mime: "image/jpeg") }
                                            await store.postStory(author: username, caption: storyText.isEmpty ? "История ✨" : storyText, mediaUrl: u, bgHex: topHex)
                                            storyText = ""; storyPhoto = nil; showStory = false
                                        }
                                    }
                                }.navigationTitle("История")
                            }.presentationDetents([.medium])
                        }
                        .fullScreenCover(item: $viewStory) { s in
                            ZStack {
                                Color.black.ignoresSafeArea()
                                if let u = s.media_url, let url = URL(string: u) { AsyncImage(url: url) { i in i.resizable().scaledToFit() } placeholder: { ProgressView() } }
                                VStack {
                                    HStack { Text(s.author).bold().foregroundStyle(.white); Spacer(); Button("Закрыть") { viewStory = nil } }.padding()
                                    Spacer()
                                    Text(s.caption).foregroundStyle(.white).padding().background(.ultraThinMaterial).clipShape(Capsule()).padding(.bottom, 40)
                                }
                            }
                        }
                    }.tabItem { Label("Чаты", systemImage: "bubble.left.and.bubble.right.fill") }

                    NavigationStack {
                        Form {
                            Section("Профиль (\(username))") {
                                HStack {
                                    AvatarView(profile: store.profiles[username] ?? UserProfile(username: username, bio: "", avatar: "😎", avatar_url: nil), size: 64)
                                    PhotosPicker("Сменить фото", selection: $avatarPhoto, matching: .images)
                                        .onChange(of: avatarPhoto) { item in
                                            Task {
                                                if let item, let d = try? await item.loadTransferable(type: Data.self), let u = await store.uploadFile(data: d, fileName: "av.jpg", mime: "image/jpeg") {
                                                    await store.saveProfile(username: username, bio: bioInput, avatar: "😎", avatarUrl: u)
                                                }
                                            }
                                        }
                                }
                                TextField("О себе...", text: $bioInput)
                                Button("Сохранить") { Task { await store.saveProfile(username: username, bio: bioInput, avatar: "😎", avatarUrl: store.profiles[username]?.avatar_url) } }
                            }
                            Section("Темы и конструктор 🎨") {
                                Button("Ночь ТГ") { topHex = "#0F172A"; botHex = "#1E293B"; accHex = "#06B6D4"; isDark = true }
                                Button("День") { topHex = "#DBEAFE"; botHex = "#F8FAFC"; accHex = "#2563EB"; isDark = false }
                                ColorPicker("Верх фона", selection: Binding(get: { theme.topColor }, set: { topHex = $0.toHex() }))
                                ColorPicker("Низ фона", selection: Binding(get: { theme.bottomColor }, set: { botHex = $0.toHex() }))
                                ColorPicker("Цвет акцента", selection: Binding(get: { theme.accentColor }, set: { accHex = $0.toHex() }))
                                Toggle("Тёмный текст", isOn: $isDark)
                                Slider(value: $glass, in: 0.2...1.0)
                            }
                            Section("Чёрный список и жалобы") {
                                NavigationLink("Чёрный список (\(store.blockedUsers.count))") {
                                    List(Array(store.blockedUsers), id: \.self) { b in HStack { Text(b); Spacer(); Button("Разблок") { store.toggleBlock(b) } } }
                                }
                                NavigationLink("Жалобы (\(store.reports.count))") {
                                    List(store.reports) { r in Text("\(r.reported_user): \(r.message_text)") }.onAppear { Task { await store.fetchReports() } }
                                }
                            }
                            Button("Выйти", role: .destructive) { username = "" }
                        }.navigationTitle("Настройки").onAppear { bioInput = store.profiles[username]?.bio ?? "" }
                    }.tabItem { Label("Настройки", systemImage: "gearshape.fill") }
                }.tint(theme.accentColor).onAppear { store.startPolling() }.onDisappear { store.stopPolling() }
            }
        }.preferredColorScheme(theme.isDark ? .dark : .light)
    }
}

extension Color {
    init?(hex: String) {
        let c = hex.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: "#", with: "")
        guard c.count == 6, let v = UInt64(c, radix: 16) else { return nil }
        self.init(red: Double((v >> 16) & 0xFF)/255, green: Double((v >> 8) & 0xFF)/255, blue: Double(v & 0xFF)/255)
    }
    func toHex() -> String {
        let c = UIColor(self).cgColor.components ?? [0, 0, 0, 1]
        return String(format: "#%02X%02X%02X", Int((c.count > 0 ? c[0] : 0)*255), Int((c.count > 1 ? c[1] : 0)*255), Int((c.count > 2 ? c[2] : 0)*255))
    }
}

import SwiftUI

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
    @State private var inspectedUser: UserProfile?
    @State private var messageToReport: Message?
    @State private var showReportsAdmin = false
    
    var theme: FonTheme { FonTheme(rawValue: selectedThemeRaw) ?? .night }
    
    var body: some View {
        ZStack {
            LinearGradient(colors: theme.gradient, startPoint: .topLeading, endPoint: .bottomTrailing)
                .ignoresSafeArea()
            
            if username.isEmpty {
                VStack(spacing: 20) {
                    Text("Fon-x")
                        .font(.system(size: 42, weight: .heavy, design: .rounded))
                        .foregroundStyle(theme.isDark ? .white : .black)
                    
                    Text("Мессенджер нового поколения")
                        .font(.subheadline)
                        .foregroundStyle(theme.isDark ? .white.opacity(0.7) : .black.opacity(0.6))
                    
                    TextField("Придумай свой ник...", text: $nameInput)
                        .padding()
                        .background(.ultraThinMaterial)
                        .clipShape(RoundedRectangle(cornerRadius: 16))
                        .overlay(RoundedRectangle(cornerRadius: 16).stroke(.white.opacity(0.3), lineWidth: 1))
                        .padding(.horizontal, 32)
                    
                    Button {
                        let clean = nameInput.trimmingCharacters(in: .whitespaces)
                        if !clean.isEmpty {
                            username = clean
                            Task { await chat.saveProfile(username: clean, bio: "Привет! Я в Fon-x", avatar: "😎") }
                        }
                    } label: {
                        Text("Войти в Fon-x")
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                            .padding()
                            .background(theme.accent)
                            .foregroundStyle(.white)
                            .clipShape(RoundedRectangle(cornerRadius: 16))
                    }
                    .padding(.horizontal, 32)
                }
            } else {
                NavigationStack {
                    VStack(spacing: 0) {
                        ScrollViewReader { proxy in
                            ScrollView {
                                LazyVStack(spacing: 12) {
                                    ForEach(chat.messages) { msg in
                                        let profile = chat.profiles[msg.sender] ?? UserProfile(username: msg.sender, bio: "", avatar: "👤")
                                        LiquidMessageBubble(
                                            message: msg,
                                            profile: profile,
                                            isMe: msg.sender == username,
                                            theme: theme,
                                            onTapProfile: { inspectedUser = profile },
                                            onReport: { messageToReport = msg }
                                        )
                                        .id(msg.id)
                                    }
                                }
                                .padding()
                            }
                            .onChange(of: chat.messages) { _ in
                                if let lastId = chat.messages.last?.id {
                                    withAnimation { proxy.scrollTo(lastId, anchor: .bottom) }
                                }
                            }
                        }
                        
                        HStack(spacing: 10) {
                            TextField("Сообщение...", text: $messageText)
                                .padding(.horizontal, 14)
                                .padding(.vertical, 10)
                                .background(.ultraThinMaterial)
                                .clipShape(Capsule())
                                .overlay(Capsule().stroke(.white.opacity(0.35), lineWidth: 1))
                            
                            Button {
                                let text = messageText
                                messageText = ""
                                Task { await chat.sendMessage(sender: username, text: text) }
                            } label: {
                                Image(systemName: "paperplane.fill")
                                    .font(.system(size: 18, weight: .bold))
                                    .foregroundStyle(.white)
                                    .padding(12)
                                    .background(theme.accent)
                                    .clipShape(Circle())
                                    .shadow(color: theme.accent.opacity(0.5), radius: 6)
                            }
                            .disabled(messageText.trimmingCharacters(in: .whitespaces).isEmpty)
                        }
                        .padding(.horizontal)
                        .padding(.vertical, 10)
                        .background(.ultraThinMaterial)
                    }
                    .navigationTitle("Fon-x")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .topBarLeading) {
                            Button { showMyProfile = true } label: {
                                HStack(spacing: 4) {
                                    Text(chat.profiles[username]?.avatar ?? "😎")
                                    Text(username).font(.subheadline.bold())
                                }
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5)
                                .background(.ultraThinMaterial)
                                .clipShape(Capsule())
                            }
                        }
                        ToolbarItem(placement: .topBarTrailing) {
                            HStack(spacing: 12) {
                                Button {
                                    Task { await chat.loadReports() }
                                    showReportsAdmin = true
                                } label: {
                                    Image(systemName: "exclamationmark.shield.fill")
                                }
                                Button { showThemes = true } label: {
                                    Image(systemName: "paintpalette.fill")
                                }
                            }
                        }
                    }
                    .onAppear { chat.startPolling() }
                    .onDisappear { chat.stopPolling() }
                    .sheet(isPresented: $showThemes) {
                        ThemePickerSheet(selectedThemeRaw: $selectedThemeRaw)
                            .presentationDetents([.medium])
                    }
                    .sheet(isPresented: $showMyProfile) {
                        MyProfileSheet(chat: chat, username: $username)
                            .presentationDetents([.medium])
                    }
                    .sheet(item: $inspectedUser) { user in
                        UserInspectSheet(user: user, onReportUser: {
                            messageToReport = Message(id: nil, sender: user.username, content: "[Жалоба на профиль]", created_at: nil)
                        })
                        .presentationDetents([.fraction(0.45)])
                    }
                    .confirmationDialog("Пожаловаться на сообщение?", isPresented: Binding(
                        get: { messageToReport != nil },
                        set: { if !$0 { messageToReport = nil } }
                    ), titleVisibility: .visible) {
                        Button("Спам или реклама", role: .destructive) { submitReport("Спам") }
                        Button("Оскорбления", role: .destructive) { submitReport("Оскорбления") }
                        Button("Другое нарушение", role: .destructive) { submitReport("Другое") }
                        Button("Отмена", role: .cancel) {}
                    }
                    .sheet(isPresented: $showReportsAdmin) {
                        ReportsAdminSheet(chat: chat)
                    }
                }
            }
        }
        .preferredColorScheme(theme.isDark ? .dark : .light)
    }
    
    func submitReport(_ reason: String) {

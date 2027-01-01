import SwiftUI
import AVFoundation

struct FonThemeConfig {
    let topColor: Color; let bottomColor: Color; let accentColor: Color
    let glassOpacity: Double; let isDark: Bool
}

struct AvatarView: View {
    let profile: UserProfile; let size: CGFloat
    var body: some View {
        if let u = profile.avatar_url, let url = URL(string: u) {
            AsyncImage(url: url) { i in i.resizable().scaledToFill() } placeholder: { Text(profile.avatar) }
                .frame(width: size, height: size).clipShape(Circle())
        } else {
            Text(profile.avatar).font(.system(size: size * 0.5)).frame(width: size, height: size)
                .background(.ultraThinMaterial).clipShape(Circle())
        }
    }
}

struct GiftCatalogSheet: View {
    @ObservedObject var store: FonStore
    let sender: String; let recipient: String; let roomId: String; let theme: FonThemeConfig
    @Environment(\.dismiss) var dismiss
    @State private var sel = ("🧸", "Мишка", 15); @State private var note = "От души!"

    let list: [(String, String, Int)] = [
        ("🧸", "Мишка", 15), ("🌹", "Роза", 25), ("🎂", "Торт", 50), ("💐", "Букет", 50),
        ("❤️", "Сердце", 15), ("🍾", "Шампанское", 50), ("💎", "Кристалл", 100), ("👑", "Корона", 250),
        ("🚀", "Ракета", 100), ("🏆", "Кубок", 150), ("🔥", "Феникс", 200), ("🛸", "НЛО", 150),
        ("🐸", "Пепе", 500), ("🦆", "Уточка", 75), ("⛏️", "Кирка", 100), ("💀", "Череп", 66),
        ("👻", "Призрак", 40), ("🐱", "Кот-хакер", 120), ("🎄", "Ёлка", 50), ("🎅", "Санта", 100),
        ("🎆", "Салют", 75), ("⛄️", "Снеговик", 30), ("🎁", "Сюрприз", 50), ("⭐️", "Звезда", 25)
    ]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    Text(sel.0).font(.system(size: 68))
                    Text("\(sel.1) • ⭐️ \(sel.2)").font(.headline)
                    TextField("Подпись...", text: $note).textFieldStyle(.roundedBorder).padding(.horizontal)
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 4), spacing: 10) {
                        ForEach(list, id: \.1) { item in
                            Button { sel = item } label: {
                                VStack { Text(item.0).font(.title); Text("⭐️\(item.2)").font(.caption2) }
                                    .frame(maxWidth: .infinity).padding(6)
                                    .background(sel.1 == item.1 ? theme.accentColor.opacity(0.3) : Color(.systemGray6))
                                    .clipShape(RoundedRectangle(cornerRadius: 12))
                            }
                        }
                    }.padding(.horizontal)
                    Button("Подарить за ⭐️ \(sel.2)") {
                        Task { await store.sendGift(sender: sender, recipient: recipient, emoji: sel.0, title: sel.1, note: note, room: roomId); dismiss() }
                    }.buttonStyle(.borderedProminent).tint(theme.accentColor)
                }.padding(.vertical)
            }.navigationTitle("Подарок").navigationBarTitleDisplayMode(.inline)
        }
    }
}

struct UserProfileModal: View {
    @ObservedObject var store: FonStore
    let currentUser: String; let user: UserProfile; let roomId: String; let theme: FonThemeConfig; let onCall: () -> Void
    @State private var showGift = false
    var userGifts: [GiftItem] { store.gifts.filter { $0.recipient == user.username } }

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                AvatarView(profile: user, size: 90)
                Text(user.username).font(.title2.bold())
                Text(user.bio).foregroundStyle(.secondary)
                HStack {
                    Button("Звонок", action: onCall).buttonStyle(.borderedProminent).tint(theme.accentColor)
                    Button("Подарок 🎁") { showGift = true }.buttonStyle(.borderedProminent).tint(.pink)
                    Button(store.blockedUsers.contains(user.username) ? "Разблок" : "Блок", role: .destructive) { store.toggleBlock(user.username) }.buttonStyle(.bordered)
                }
                if !userGifts.isEmpty {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 3), spacing: 8) {
                        ForEach(userGifts) { g in
                            VStack { Text(g.emoji).font(.largeTitle); Text(g.title).font(.caption.bold()) }
                                .frame(maxWidth: .infinity).padding(6).background(.ultraThinMaterial).clipShape(RoundedRectangle(cornerRadius: 12))
                        }
                    }.padding(.horizontal)
                }
            }.padding(.vertical)
        }.sheet(isPresented: $showGift) { GiftCatalogSheet(store: store, sender: currentUser, recipient: user.username, roomId: roomId, theme: theme) }
    }
}

struct CallScreenView: View {
    let roomTitle: String; let theme: FonThemeConfig
    @Environment(\.dismiss) var dismiss
    @State private var isLoud = true; @State private var camOn = true; @State private var muted = false

    var body: some View {
        ZStack {
            LinearGradient(colors: [theme.topColor, theme.bottomColor], startPoint: .top, endPoint: .bottom).ignoresSafeArea()
            VStack(spacing: 24) {
                Spacer()
                RoundedRectangle(cornerRadius: 28).fill(.ultraThinMaterial).frame(width: 240, height: 300)
                    .overlay(VStack(spacing: 12) {
                        Image(systemName: camOn ? "video.fill" : "video.slash.fill").font(.system(size: 50))
                        Text(camOn ? "Камера включена" : "Камера выключена").font(.headline)
                        Text(roomTitle).font(.caption).foregroundStyle(.secondary)
                    })
                Text(isLoud ? "Звук: Громко" : "Звук: Тихо").padding(.horizontal, 16).padding(.vertical, 8).background(.ultraThinMaterial).clipShape(Capsule())
                Spacer()
                HStack(spacing: 10) {
                    Button {
                        isLoud.toggle()
                        try? AVAudioSession.sharedInstance().setCategory(.playAndRecord, mode: .voiceChat)
                        try? AVAudioSession.sharedInstance().overrideOutputAudioPort(isLoud ? .speaker : .none)
                    } label: { VStack { Image(systemName: isLoud ? "speaker.wave.3.fill" : "ear.fill").frame(width: 50, height: 50).background(theme.accentColor).foregroundStyle(.white).clipShape(Circle()); Text(isLoud ? "Громко" : "Тихо").font(.caption2) }.frame(maxWidth: .infinity) }
                    Button { camOn.toggle() } label: { VStack { Image(systemName: camOn ? "video.fill" : "video.slash.fill").frame(width: 50, height: 50).background(camOn ? theme.accentColor : .gray).foregroundStyle(.white).clipShape(Circle()); Text("Камера").font(.caption2) }.frame(maxWidth: .infinity) }
                    Button { muted.toggle() } label: { VStack { Image(systemName: muted ? "mic.slash.fill" : "mic.fill").frame(width: 50, height: 50).background(muted ? .gray : theme.accentColor).foregroundStyle(.white).clipShape(Circle()); Text("Микрофон").font(.caption2).lineLimit(1).minimumScaleFactor(0.8) }.frame(maxWidth: .infinity) }
                    Button { dismiss() } label: { VStack { Image(systemName: "phone.down.fill").frame(width: 50, height: 50).background(.red).foregroundStyle(.white).clipShape(Circle()); Text("Сброс").font(.caption2) }.frame(maxWidth: .infinity) }
                }.padding(12).background(.ultraThinMaterial).clipShape(RoundedRectangle(cornerRadius: 28)).padding(.horizontal, 16)
            }
        }
    }
}
// END OF COMPONENTS

import SwiftUI

struct ChatMsg: Codable, Identifiable, Equatable {
    let id: Int
    let sender: String
    let content: String
    let room: String?
    let media_url: String?
    let media_type: String?
}

struct UserProfile: Codable, Identifiable, Equatable {
    var id: String { username }
    let username: String
    var bio: String
    var avatar: String
    var avatar_url: String?
}

struct ChannelItem: Codable, Identifiable, Equatable {
    let id: String
    let title: String
    let owner: String
    let avatar: String
    let bio: String
}

struct StoryItem: Codable, Identifiable, Equatable {
    let id: Int
    let author: String
    let caption: String
    let media_url: String?
    let bg_hex: String
}

struct GiftItem: Codable, Identifiable, Equatable {
    let id: Int
    let sender: String
    let recipient: String
    let emoji: String
    let title: String
    let note: String
}

struct ReportItem: Codable, Identifiable {
    let id: Int?
    let reporter: String
    let reported_user: String
    let message_text: String
    let reason: String
}

@MainActor
class FonStore: ObservableObject {
    let supabaseURL = "https://supabase.co"
    let supabaseKey = "sb_publishable_12qPTecGH5uqs5me57Yy9g_IoJzYZBA"

    @Published var messages: [ChatMsg] = []
    @Published var profiles: [String: UserProfile] = [:]
    @Published var channels: [ChannelItem] = []
    @Published var stories: [StoryItem] = []
    @Published var gifts: [GiftItem] = []
    @Published var reports: [ReportItem] = []
    @Published var isUploading = false

    @AppStorage("fonx_blocked") private var blockedRaw = ""
    @AppStorage("fonx_subs") private var subsRaw = ""

    var blockedUsers: Set<String> {
        get { Set(blockedRaw.split(separator: ",").map(String.init)) }
        set { blockedRaw = newValue.joined(separator: ",") }
    }

    var subscribedChannels: Set<String> {
        get { Set(subsRaw.split(separator: ",").map(String.init)) }
        set { subsRaw = newValue.joined(separator: ",") }
    }

    private var timer: Timer?

    func toggleBlock(_ user: String) {
        var set = blockedUsers
        if set.contains(user) { set.remove(user) } else { set.insert(user) }
        blockedUsers = set
        objectWillChange.send()
    }

    func toggleSub(_ chId: String) {
        var set = subscribedChannels
        if set.contains(chId) { set.remove(chId) } else { set.insert(chId) }
        subscribedChannels = set
        objectWillChange.send()
    }

    func startPolling() {
        Task { await refreshAll() }
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 2.5, repeats: true) { _ in
            Task { @MainActor in await self.refreshAll() }
        }
    }

    func stopPolling() { timer?.invalidate() }

    func refreshAll() async {
        await fetchMessages()
        await fetchProfiles()
        await fetchChannels()
        await fetchStories()
        await fetchGifts()
    }

    private func req(_ path: String, method: String = "GET", body: Data? = nil, headers: [String: String] = [:]) -> URLRequest? {
        guard let url = URL(string: "\(supabaseURL)/rest/v1/\(path)") else { return nil }
        var r = URLRequest(url: url)
        r.httpMethod = method
        r.setValue(supabaseKey, forHTTPHeaderField: "apikey")
        r.setValue("application/json", forHTTPHeaderField: "Content-Type")
        for (k, v) in headers { r.setValue(v, forHTTPHeaderField: k) }
        r.httpBody = body
        return r
    }

    func uploadFile(data: Data, fileName: String, mime: String) async -> String? {
        isUploading = true
        defer { isUploading = false }
        let safe = "\(Int(Date().timeIntervalSince1970))_\(fileName.replacingOccurrences(of: " ", with: "_"))"
        guard let url = URL(string: "\(supabaseURL)/storage/v1/object/media/\(safe)") else { return nil }
        var r = URLRequest(url: url)
        r.httpMethod = "POST"
        r.setValue(supabaseKey, forHTTPHeaderField: "apikey")
        r.setValue(mime, forHTTPHeaderField: "Content-Type")
        r.httpBody = data
        if let (_, resp) = try? await URLSession.shared.data(for: r),
           let http = resp as? HTTPURLResponse, (200...299).contains(http.statusCode) {
            return "\(supabaseURL)/storage/v1/object/public/media/\(safe)"
        }
        return nil
    }

    func fetchMessages() async {
        guard let r = req("messages?select=*&order=id.asc") else { return }
        if let (d, _) = try? await URLSession.shared.data(for: r),
           let list = try? JSONDecoder().decode([ChatMsg].self, from: d), list != messages {
            withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) { messages = list }
        }
    }

    func sendText(sender: String, text: String, room: String, type: String = "text", mediaUrl: String? = nil) async {
        let clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return }
        var payload: [String: Any] = ["sender": sender, "content": clean, "room": room, "media_type": type]
        if let mediaUrl { payload["media_url"] = mediaUrl }
        guard let body = try? JSONSerialization.data(withJSONObject: payload),
              let r = req("messages", method: "POST", body: body) else { return }
        _ = try? await URLSession.shared.data(for: r)
        await fetchMessages()
    }

    func uploadAndSend(sender: String, room: String, data: Data, fileName: String, mime: String, type: String, caption: String) async {
        if let url = await uploadFile(data: data, fileName: fileName, mime: mime) {
            await sendText(sender: sender, text: caption, room: room, type: type, mediaUrl: url)
        }
    }

    func fetchProfiles() async {
        guard let r = req("profiles?select=*") else { return }
        if let (d, _) = try? await URLSession.shared.data(for: r),
           let list = try? JSONDecoder().decode([UserProfile].self, from: d) {
            var map: [String: UserProfile] = [:]
            for p in list { map[p.username] = p }
            profiles = map
        }
    }

    func saveProfile(username: String, bio: String, avatar: String, avatarUrl: String?) async {
        var payload: [String: Any] = ["username": username, "bio": bio, "avatar": avatar]
        if let avatarUrl { payload["avatar_url"] = avatarUrl }
        guard let body = try? JSONSerialization.data(withJSONObject: payload),
              let r = req("profiles", method: "POST", body: body, headers: ["Prefer": "resolution=merge-duplicates"]) else { return }
        _ = try? await URLSession.shared.data(for: r)
        await fetchProfiles()
    }

    func fetchChannels() async {
        guard let r = req("channels?select=*") else { return }
        if let (d, _) = try? await URLSession.shared.data(for: r),
           let list = try? JSONDecoder().decode([ChannelItem].self, from: d), list != channels {
            channels = list
        }
    }

    func createChannel(title: String, owner: String, avatar: String, bio: String) async {
        let id = "ch_\(Int(Date().timeIntervalSince1970))"
        let body = try? JSONSerialization.data(withJSONObject: ["id": id, "title": title, "owner": owner, "avatar": avatar, "bio": bio])
        guard let r = req("channels", method: "POST", body: body) else { return }
        _ = try? await URLSession.shared.data(for: r)
        toggleSub(id)
        await fetchChannels()
    }

    func fetchStories() async {
        guard let r = req("stories?select=*&order=id.desc") else { return }
        if let (d, _) = try? await URLSession.shared.data(for: r),
           let list = try? JSONDecoder().decode([StoryItem].self, from: d), list != stories {
            stories = list
        }
    }

    func postStory(author: String, caption: String, mediaUrl: String?, bgHex: String) async {
        var payload: [String: Any] = ["author": author, "caption": caption, "bg_hex": bgHex]
        if let mediaUrl { payload["media_url"] = mediaUrl }
        guard let body = try? JSONSerialization.data(withJSONObject: payload),
              let r = req("stories", method: "POST", body: body) else { return }
        _ = try? await URLSession.shared.data(for: r)
        await fetchStories()
    }

    func fetchGifts() async {
        guard let r = req("gifts?select=*&order=id.desc") else { return }
        if let (d, _) = try? await URLSession.shared.data(for: r),
           let list = try? JSONDecoder().decode([GiftItem].self, from: d), list != gifts {
            gifts = list
        }
    }

    func sendGift(sender: String, recipient: String, emoji: String, title: String, note: String, room: String) async {
        let body = try? JSONSerialization.data(withJSONObject: ["sender": sender, "recipient": recipient, "emoji": emoji, "title": title, "note": note])
        if let r = req("gifts", method: "POST", body: body) {
            _ = try? await URLSession.shared.data(for: r)
        }
        await sendText(sender: sender, text: "\(emoji) Подарок «\(title)»: \(note)", room: room, type: "gift")
        await fetchGifts()
    }

    func sendReport(reporter: String, target: String, text: String, reason: String) async {
        let body = try? JSONSerialization.data(withJSONObject: ["reporter": reporter, "reported_user": target, "message_text": text, "reason": reason])
        guard let r = req("reports", method: "POST", body: body) else { return }
        _ = try? await URLSession.shared.data(for: r)
    }

    func fetchReports() async {
        guard let r = req("reports?select=*&order=id.desc") else { return }
        if let (d, _) = try? await URLSession.shared.data(for: r),
           let list = try? JSONDecoder().decode([ReportItem].self, from: d) {
            reports = list
        }
    }
}
// END OF FILE

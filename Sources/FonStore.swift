import SwiftUI
import AVFoundation

struct ChatMsg: Codable, Identifiable, Equatable {
    let id: Int?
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
    // ВСТАВЬ СВОИ ДАННЫЕ ИЗ SUPABASE:
    let supabaseURL = "https://rmirzijdarlvkytxuxnv.supabase.co"
    let supabaseKey = "sb_publishable_12gPTecGH5uqs5me57Yy9g_IoJzYZBA"

    @Published var messages: [ChatMsg] = []
    @Published var profiles: [String: UserProfile] = [:]
    @Published var reports: [ReportItem] = []
    @Published var isUploading = false

    private var timer: Timer?

    func startPolling() {
        Task {
            await fetchMessages()
            await fetchProfiles()
        }
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 2.0, repeats: true) { _ in
            Task { @MainActor in await self.fetchMessages() }
        }
    }

    func stopPolling() { timer?.invalidate() }

    private func req(_ path: String, method: String = "GET", body: Data? = nil, headers: [String: String] = [:]) -> URLRequest? {
        guard let url = URL(string: "\(supabaseURL)/rest/v1/\(path)") else { return nil }
        var r = URLRequest(url: url)
        r.httpMethod = method
        r.setValue(supabaseKey, forHTTPHeaderField: "apikey")
        r.setValue("Bearer \(supabaseKey)", forHTTPHeaderField: "Authorization")
        r.setValue("application/json", forHTTPHeaderField: "Content-Type")
        for (k, v) in headers { r.setValue(v, forHTTPHeaderField: k) }
        r.httpBody = body
        return r
    }

    func fetchMessages() async {
        guard let r = req("messages?select=*&order=id.asc") else { return }
        if let (data, _) = try? await URLSession.shared.data(for: r),
           let list = try? JSONDecoder().decode([ChatMsg].self, from: data),
           list != messages {
            messages = list
        }
    }

    func sendText(sender: String, text: String, room: String) async {
        let clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return }
        let body = try? JSONSerialization.data(withJSONObject: [
            "sender": sender, "content": clean, "room": room, "media_type": "text"
        ])
        guard let r = req("messages", method: "POST", body: body) else { return }
        _ = try? await URLSession.shared.data(for: r)
        await fetchMessages()
    }

    func uploadAndSend(sender: String, room: String, data: Data, fileName: String, mime: String, type: String, caption: String) async {
        isUploading = true
        defer { isUploading = false }
        let safeName = "\(Int(Date().timeIntervalSince1970))_\(fileName.replacingOccurrences(of: " ", with: "_"))"
        guard let uploadURL = URL(string: "\(supabaseURL)/storage/v1/object/media/\(safeName)") else { return }
        var upReq = URLRequest(url: uploadURL)
        upReq.httpMethod = "POST"
        upReq.setValue(supabaseKey, forHTTPHeaderField: "apikey")
        upReq.setValue("Bearer \(supabaseKey)", forHTTPHeaderField: "Authorization")
        upReq.setValue(mime, forHTTPHeaderField: "Content-Type")
        upReq.httpBody = data

        if let (_, resp) = try? await URLSession.shared.data(for: upReq),
           let http = resp as? HTTPURLResponse, (200...299).contains(http.statusCode) {
            let publicURL = "\(supabaseURL)/storage/v1/object/public/media/\(safeName)"
            let payload: [String: Any] = [
                "sender": sender, "content": caption, "room": room,
                "media_url": publicURL, "media_type": type
            ]
            if let body = try? JSONSerialization.data(withJSONObject: payload),
               let msgReq = req("messages", method: "POST", body: body) {
                _ = try? await URLSession.shared.data(for: msgReq)
                await fetchMessages()
            }
        }
    }

    func fetchProfiles() async {
        guard let r = req("profiles?select=*") else { return }
        if let (data, _) = try? await URLSession.shared.data(for: r),
           let list = try? JSONDecoder().decode([UserProfile].self, from: data) {
            var map: [String: UserProfile] = [:]
            for p in list { map[p.username] = p }
            profiles = map
        }
    }

    func saveProfile(username: String, bio: String, avatar: String) async {
        let body = try? JSONSerialization.data(withJSONObject: ["username": username, "bio": bio, "avatar": avatar])
        guard let r = req("profiles", method: "POST", body: body, headers: ["Prefer": "resolution=merge-duplicates"]) else { return }
        _ = try? await URLSession.shared.data(for: r)
        await fetchProfiles()
    }

    func sendReport(reporter: String, target: String, text: String, reason: String) async {
        let body = try? JSONSerialization.data(withJSONObject: [
            "reporter": reporter, "reported_user": target, "message_text": text, "reason": reason
        ])
        guard let r = req("reports", method: "POST", body: body) else { return }
        _ = try? await URLSession.shared.data(for: r)
    }

    func fetchReports() async {
        guard let r = req("reports?select=*&order=id.desc") else { return }
        if let (data, _) = try? await URLSession.shared.data(for: r),
           let list = try? JSONDecoder().decode([ReportItem].self, from: data) {
            reports = list
        }
    }
}

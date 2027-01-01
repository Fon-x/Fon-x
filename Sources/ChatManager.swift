import Foundation

struct Message: Codable, Identifiable, Equatable {
    let id: Int?
    let sender: String
    let content: String
    let created_at: String?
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
class ChatManager: ObservableObject {
    @Published var messages: [Message] = []
    @Published var profiles: [String: UserProfile] = [:]
    @Published var reports: [ReportItem] = []
    
    // ВСТАВЬ СВОИ ДАННЫЕ ИЗ SUPABASE
    let baseURL = "ВСТАВЬ_СЮДА_PROJECT_URL"
    let apiKey = "ВСТАВЬ_СЮДА_ANON_КЛЮЧ"
    
    private var timer: Timer?
    
    func startPolling() {
        Task {
            await loadMessages()
            await loadProfiles()
        }
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 2.0, repeats: true) { _ in
            Task { @MainActor in
                await self.loadMessages()
            }
        }
    }
    
    func stopPolling() {
        timer?.invalidate()
    }
    
    private func makeRequest(endpoint: String, method: String = "GET", body: Data? = nil, extraHeaders: [String: String] = [:]) -> URLRequest? {
        guard let url = URL(string: "\(baseURL)/rest/v1/\(endpoint)") else { return nil }
        var req = URLRequest(url: url)
        req.httpMethod = method
        req.setValue(apiKey, forHTTPHeaderField: "apikey")
        req.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        for (k, v) in extraHeaders { req.setValue(v, forHTTPHeaderField: k) }
        req.httpBody = body
        return req
    }
    
    func loadMessages() async {
        guard let req = makeRequest(endpoint: "messages?select=*&order=id.asc") else { return }
        if let (data, _) = try? await URLSession.shared.data(for: req),
           let decoded = try? JSONDecoder().decode([Message].self, from: data) {
            if decoded != self.messages {
                self.messages = decoded
            }
        }
    }
    
    func sendMessage(sender: String, text: String) async {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let payload = ["sender": sender, "content": trimmed]
        guard let body = try? JSONSerialization.data(withJSONObject: payload),
              let req = makeRequest(endpoint: "messages", method: "POST", body: body) else { return }
        _ = try? await URLSession.shared.data(for: req)
        await loadMessages()
    }
    
    func loadProfiles() async {
        guard let req = makeRequest(endpoint: "profiles?select=*") else { return }
        if let (data, _) = try? await URLSession.shared.data(for: req),
           let decoded = try? JSONDecoder().decode([UserProfile].self, from: data) {
            var dict: [String: UserProfile] = [:]
            for p in decoded { dict[p.username] = p }
            self.profiles = dict
        }
    }
    
    func saveProfile(username: String, bio: String, avatar: String) async {
        let payload = ["username": username, "bio": bio, "avatar": avatar]
        guard let body = try? JSONSerialization.data(withJSONObject: payload),
              let req = makeRequest(endpoint: "profiles", method: "POST", body: body, extraHeaders: ["Prefer": "resolution=merge-duplicates"]) else { return }
        _ = try? await URLSession.shared.data(for: req)
        await loadProfiles()
    }
    
    func sendReport(reporter: String, reportedUser: String, messageText: String, reason: String) async {
        let payload = [
            "reporter": reporter,
            "reported_user": reportedUser,
            "message_text": messageText,
            "reason": reason
        ]
        guard let body = try? JSONSerialization.data(withJSONObject: payload),
              let req = makeRequest(endpoint: "reports", method: "POST", body: body) else { return }
        _ = try? await URLSession.shared.data(for: req)
    }
    
    func loadReports() async {
        guard let req = makeRequest(endpoint: "reports?select=*&order=id.desc") else { return }
        if let (data, _) = try? await URLSession.shared.data(for: req),
           let decoded = try? JSONDecoder().decode([ReportItem].self, from: data) {
            self.reports = decoded
        }
    }
}

import SwiftUI

struct ChatMsg: Codable, Identifiable, Equatable {
    let id: Int?
    let sender: String
    let content: String
}

struct ContentView: View {
    // ВСТАВЬ СВОИ ДАННЫЕ ИЗ SUPABASE:
    let supabaseURL = "https://rmirzijdarlvkytxuxnv.supabase.co"
    let supabaseKey = "sb_publishable_12gPTecGH5uqs5me57Yy9g_IoJzYZBA"

    @AppStorage("fonx_user") private var username = ""
    @State private var nickInput = ""
    @State private var textInput = ""
    @State private var messages: [ChatMsg] = []
    @State private var timer: Timer?

    var body: some View {
        if username.isEmpty {
            VStack(spacing: 20) {
                Text("Fon-x")
                    .font(.system(size: 40, weight: .bold, design: .rounded))
                TextField("Твой ник...", text: $nickInput)
                    .textFieldStyle(.roundedBorder)
                    .padding(.horizontal, 40)
                Button("Войти") {
                    let clean = nickInput.trimmingCharacters(in: .whitespaces)
                    if !clean.isEmpty { username = clean }
                }
                .buttonStyle(.borderedProminent)
            }
        } else {
            NavigationStack {
                VStack(spacing: 0) {
                    ScrollViewReader { proxy in
                        ScrollView {
                            LazyVStack(spacing: 10) {
                                ForEach(messages) { msg in
                                    HStack {
                                        if msg.sender == username { Spacer() }
                                        VStack(alignment: msg.sender == username ? .trailing : .leading, spacing: 2) {
                                            if msg.sender != username {
                                                Text(msg.sender)
                                                    .font(.caption)
                                                    .foregroundStyle(.secondary)
                                            }
                                            Text(msg.content)
                                                .padding(.horizontal, 14)
                                                .padding(.vertical, 10)
                                                .background(msg.sender == username ? Color.blue : Color(.systemGray5))
                                                .foregroundStyle(msg.sender == username ? .white : .primary)
                                                .clipShape(RoundedRectangle(cornerRadius: 16))
                                        }
                                        if msg.sender != username { Spacer() }
                                    }
                                    .id(msg.id)
                                }
                            }
                            .padding()
                        }
                        .onChange(of: messages) { _ in
                            if let last = messages.last?.id {
                                proxy.scrollTo(last, anchor: .bottom)
                            }
                        }
                    }

                    Divider()

                    HStack {
                        TextField("Сообщение...", text: $textInput)
                            .textFieldStyle(.roundedBorder)
                        Button {
                            let t = textInput.trimmingCharacters(in: .whitespacesAndNewlines)
                            guard !t.isEmpty else { return }
                            textInput = ""
                            Task { await send(t) }
                        } label: {
                            Image(systemName: "arrow.up.circle.fill")
                                .font(.title)
                        }
                    }
                    .padding()
                }
                .navigationTitle("Fon-x")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    Button("Выйти") { username = "" }
                }
                .onAppear {
                    Task { await fetch() }
                    timer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { _ in
                        Task { await fetch() }
                    }
                }
                .onDisappear { timer?.invalidate() }
            }
        }
    }

    func fetch() async {
        guard let url = URL(string: "\(supabaseURL)/rest/v1/messages?select=*&order=id.asc") else { return }
        var req = URLRequest(url: url)
        req.setValue(supabaseKey, forHTTPHeaderField: "apikey")
        req.setValue("Bearer \(supabaseKey)", forHTTPHeaderField: "Authorization")
        if let (data, _) = try? await URLSession.shared.data(for: req),
           let list = try? JSONDecoder().decode([ChatMsg].self, from: data) {
            await MainActor.run {
                if list != messages { messages = list }
            }
        }
    }

    func send(_ text: String) async {
        guard let url = URL(string: "\(supabaseURL)/rest/v1/messages") else { return }
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue(supabaseKey, forHTTPHeaderField: "apikey")
        req.setValue("Bearer \(supabaseKey)", forHTTPHeaderField: "Authorization")
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try? JSONSerialization.data(withJSONObject: ["sender": username, "content": text])
        _ = try? await URLSession.shared.data(for: req)
        await fetch()
    }
}

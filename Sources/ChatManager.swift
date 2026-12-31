import Foundation
import Supabase

struct Message: Codable, Identifiable, Equatable {
    let id: Int?
    let sender: String
    let content: String
    let created_at: String?
}

@MainActor
class ChatManager: ObservableObject {
    @Published var messages: [Message] = []
    
    let client = SupabaseClient(
        supabaseURL: URL(string: "ВСТАВЬ_СЮДА_PROJECT_URL")!,
        supabaseKey: "ВСТАВЬ_СЮДА_ANON_КЛЮЧ"
    )
    
    func loadMessages() async {
        do {
            let response: [Message] = try await client
                .from("messages")
                .select()
                .order("id", ascending: true)
                .execute()
                .value
            self.messages = response
        } catch {
            print("Ошибка загрузки: \(error)")
        }
    }
    
    func sendMessage(sender: String, text: String) async {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        
        let newMessage = Message(id: nil, sender: sender, content: trimmed, created_at: nil)
        do {
            try await client
                .from("messages")
                .insert(newMessage)
                .execute()
        } catch {
            print("Ошибка отправки: \(error)")
        }
    }
    
    func subscribeToMessages() async {
        let channel = client.channel("public:messages")
        let insertions = channel.postgresChange(InsertAction.self, schema: "public", table: "messages")
        
        await channel.subscribe()
        
        for await insertion in insertions {
            if let newMsg = try? insertion.decodeRecord(as: Message.self, decoder: JSONDecoder()) {
                if !self.messages.contains(where: { $0.id == newMsg.id }) {
                    self.messages.append(newMsg)
                }
            }
        }
    }
}

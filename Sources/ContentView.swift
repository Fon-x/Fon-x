import SwiftUI

struct ContentView: View {
    @StateObject private var chat = ChatManager()
    @AppStorage("username") private var username = ""
    @State private var nameInput = ""
    @State private var messageText = ""
    
    var body: some View {
        if username.isEmpty {
            VStack(spacing: 16) {
                Text("Добро пожаловать в Fon-x")
                    .font(.title2.bold())
                
                TextField("Придумай ник...", text: $nameInput)
                    .textFieldStyle(.roundedBorder)
                    .padding(.horizontal, 32)
                
                Button("Войти") {
                    let cleanName = nameInput.trimmingCharacters(in: .whitespaces)
                    if !cleanName.isEmpty {
                        username = cleanName
                    }
                }
                .buttonStyle(.borderedProminent)
            }
        } else {
            NavigationStack {
                VStack(spacing: 0) {
                    ScrollViewReader { proxy in
                        ScrollView {
                            LazyVStack(spacing: 10) {
                                ForEach(chat.messages) { msg in
                                    MessageBubble(message: msg, isMe: msg.sender == username)
                                        .id(msg.id)
                                }
                            }
                            .padding()
                        }
                        .onChange(of: chat.messages) { _ in
                            if let lastId = chat.messages.last?.id {
                                withAnimation {
                                    proxy.scrollTo(lastId, anchor: .bottom)
                                }
                            }
                        }
                    }
                    
                    Divider()
                    
                    HStack(spacing: 10) {
                        TextField("Сообщение...", text: $messageText)
                            .textFieldStyle(.roundedBorder)
                        
                        Button {
                            let textToSend = messageText
                            messageText = ""
                            Task {
                                await chat.sendMessage(sender: username, text: textToSend)
                            }
                        } label: {
                            Image(systemName: "arrow.up.circle.fill")
                                .font(.system(size: 30))
                        }
                        .disabled(messageText.trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                    .padding()
                }
                .navigationTitle("Fon-x • \(username)")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    Button("Выйти") {
                        username = ""
                    }
                    .font(.caption)
                }
                .task {
                    await chat.loadMessages()
                    await chat.subscribeToMessages()
                }
            }
        }
    }
}

struct MessageBubble: View {
    let message: Message
    let isMe: Bool
    
    var body: some View {
        HStack {
            if isMe { Spacer() }
            
            VStack(alignment: isMe ? .trailing : .leading, spacing: 4) {
                if !isMe {
                    Text(message.sender)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                
                Text(message.content)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background(isMe ? Color.blue : Color(.systemGray5))
                    .foregroundStyle(isMe ? .white : .primary)
                    .clipShape(RoundedRectangle(cornerRadius: 16))
            }
            
            if !isMe { Spacer() }
        }
    }
}

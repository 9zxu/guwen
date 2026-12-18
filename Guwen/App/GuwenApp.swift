import SwiftUI

@main
struct GuwenApp: App {
    @State private var store = LibraryStore()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(store)
                .preferredColorScheme(.dark)
                .frame(minWidth: 900, minHeight: 600)
        }
        .defaultSize(width: 1280, height: 820)
        .commands { LibraryCommands(store: store) }

        Settings {
            SettingsView().padding(.top, 8)
        }
    }
}

/// 在書架與閱讀器之間切換。
struct RootView: View {
    @Environment(LibraryStore.self) private var store
    @State private var openDocumentID: UUID?

    var body: some View {
        @Bindable var store = store
        Group {
            if let id = openDocumentID, let document = store.document(id: id) {
                ReaderView(document: document) { openDocumentID = nil }
                    .id(id)
            } else {
                LibraryView { id in
                    store.markOpened(id)
                    openDocumentID = id
                }
            }
        }
        .alert("發生錯誤", isPresented: Binding(get: { store.lastError != nil },
                                              set: { if !$0 { store.lastError = nil } })) {
            Button("好") { store.lastError = nil }
        } message: {
            Text(store.lastError ?? "")
        }
    }
}

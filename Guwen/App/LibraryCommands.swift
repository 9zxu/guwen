import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// 選單列「檔案」中的新增文獻指令。設定由 Settings scene 提供（App 選單「設定…」，⌘,）。
struct LibraryCommands: Commands {
    let store: LibraryStore

    private static let importTypes: [UTType] = [
        .plainText, UTType("net.daringfireball.markdown"), UTType(filenameExtension: "md"),
    ].compactMap { $0 }

    var body: some Commands {
        CommandGroup(replacing: .newItem) {
            Button("匯入…", action: importFiles)
                .keyboardShortcut("o", modifiers: .command)
            // 避開 ⌘V，以免攔截文字欄位的貼上。
            Button("從剪貼簿新增") {
                store.addDocument(pasted: NSPasteboard.general.string(forType: .string) ?? "")
            }
            .keyboardShortcut("v", modifiers: [.command, .shift])
        }
    }

    private func importFiles() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = Self.importTypes
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = false
        panel.message = "選擇 .txt 或 .md 檔"
        let handler: (NSApplication.ModalResponse) -> Void = { response in
            guard response == .OK else { return }
            panel.urls.forEach(store.importDocument(from:))
        }
        if let window = NSApp.keyWindow {
            panel.beginSheetModal(for: window, completionHandler: handler)
        } else {
            handler(panel.runModal())
        }
    }
}

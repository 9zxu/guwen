import SwiftUI

struct LibraryView: View {
    @Environment(LibraryStore.self) private var store
    let onOpen: (UUID) -> Void

    @State private var selection = Set<UUID>()
    @State private var renamingID: UUID?
    @State private var renameText = ""
    @State private var pendingDeletion: Set<UUID> = []

    var body: some View {
        VStack(alignment: .leading, spacing: 28) {
            Text("書架")
                .font(.system(size: 42, weight: .bold, design: .serif))

            if let recent = store.recentlyRead {
                section("繼續閱讀") {
                    Button { onOpen(recent.id) } label: { ContinueReadingCard(document: recent) }
                        .buttonStyle(.plain)
                }
            }

            section("全部") {
                if store.documents.isEmpty {
                    Text("尚無文獻。從選單列「檔案」匯入 .txt／.md（⌘O），或從剪貼簿新增（⇧⌘V）。")
                        .foregroundStyle(.secondary)
                    Spacer()
                } else {
                    documentList
                }
            }
        }
        .padding(.horizontal, 40)
        .padding(.top, 28)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .navigationTitle("")
        .alert("編輯標題", isPresented: Binding(get: { renamingID != nil },
                                              set: { if !$0 { renamingID = nil } })) {
            TextField("篇名（可留空）", text: $renameText)
            Button("取消", role: .cancel) { renamingID = nil }
            Button("儲存") {
                if let id = renamingID { store.renameDocument(id, to: renameText) }
                renamingID = nil
            }
        }
        .confirmationDialog(pendingDeletion.count > 1 ? "刪除 \(pendingDeletion.count) 篇文獻？" : "刪除這篇文獻？",
                            isPresented: Binding(get: { !pendingDeletion.isEmpty },
                                                 set: { if !$0 { pendingDeletion = [] } })) {
            Button("刪除", role: .destructive) {
                store.deleteDocuments(pendingDeletion)
                selection.subtract(pendingDeletion)
                pendingDeletion = []
            }
            .keyboardShortcut(.defaultAction)
        } message: {
            Text("文獻與其所有註釋將一併刪除，無法復原。")
        }
    }

    /// 點一下選取、點兩下開啟；支援 ⇧ 連續多選與 ⌘ 不連續選取。
    private var documentList: some View {
        List(store.documents, selection: $selection) { doc in
            DocumentRow(document: doc)
        }
        .listStyle(.inset)
        .scrollContentBackground(.hidden)
        .contextMenu(forSelectionType: UUID.self) { ids in
            if !ids.isEmpty {
                Button("刪除", role: .destructive) { pendingDeletion = ids }
                Divider()
                Button("編輯標題") { beginRename(ids) }
                    .disabled(ids.count != 1)
            }
        } primaryAction: { ids in
            if ids.count == 1, let id = ids.first { onOpen(id) }
        }
        .onDeleteCommand { if !selection.isEmpty { pendingDeletion = selection } }
    }

    private func beginRename(_ ids: Set<UUID>) {
        guard ids.count == 1, let id = ids.first, let doc = store.document(id: id) else { return }
        renameText = doc.title
        renamingID = id
    }

    private func section<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(title).font(.system(size: 24, weight: .bold, design: .serif))
            content()
        }
    }
}

struct ContinueReadingCard: View {
    let document: Document

    var body: some View {
        HStack(spacing: 16) {
            Image(systemName: "doc.text")
                .font(.system(size: 34, weight: .light))
                .foregroundStyle(.secondary)
                .frame(width: 48)
            VStack(alignment: .leading, spacing: 4) {
                Text(document.title.isEmpty ? document.preview : document.title)
                    .font(ReaderTheme.textFont(17, bold: true))
                    .lineLimit(1)
                Text("\(Int((document.progress * 100).rounded()))%")
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .padding(18)
        .frame(width: 400, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 14).fill(.white.opacity(0.07)))
        .contentShape(RoundedRectangle(cornerRadius: 14))
    }
}

/// 列表列：左側紙張 icon、篇名（可空）、右側前十字預覽。
struct DocumentRow: View {
    let document: Document

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: "doc.text")
                .font(.system(size: 18, weight: .light))
                .foregroundStyle(.secondary)
                .frame(width: 24)
            TitlePreviewLayout(titleFraction: 0.30, gapFraction: 0.10, previewFraction: 0.60) {
                Text(document.title)
                    .font(ReaderTheme.textFont(16, bold: true))
                    .lineLimit(1)
                Text(document.preview)
                    .font(ReaderTheme.textFont(14))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
        .padding(.vertical, 8)
        .contentShape(Rectangle())
    }
}

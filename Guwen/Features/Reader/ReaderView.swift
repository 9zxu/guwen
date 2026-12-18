import SwiftUI

struct ReaderView: View {
    let document: Document
    let onClose: () -> Void

    @Environment(LibraryStore.self) private var store
    @State private var controller = ReaderController()
    @State private var chapters: [Chapter]
    @State private var showAnnotations = true
    @State private var pendingDeletion: Set<UUID> = []

    init(document: Document, onClose: @escaping () -> Void) {
        self.document = document
        self.onClose = onClose
        _chapters = State(initialValue: ChapterParser.chapters(in: document.rawText))
    }

    private var annotations: [Annotation] { store.annotations(for: document.id) }

    private var currentChapterID: Chapter.ID? {
        chapters.last { $0.range.location <= controller.focusOffset }?.id ?? chapters.first?.id
    }

    var body: some View {
        @Bindable var controller = controller
        NavigationSplitView {
            chapterList
                .navigationSplitViewColumnWidth(min: 160, ideal: 200, max: 300)
        } detail: {
            AnnotatedTextView(text: document.rawText,
                              chapters: chapters,
                              annotations: annotations,
                              activeAnnotationID: controller.activeAnnotationID,
                              markStyles: AppSettings.shared.markStyles,
                              initialOffset: document.lastReadOffset,
                              controller: controller)
                .id(AppSettings.shared.textFontCJK + "|" + AppSettings.shared.textFontLatin)
                .ignoresSafeArea(edges: .bottom)
                .inspector(isPresented: $showAnnotations) {
                    AnnotationPanel(annotations: annotations,
                                    chapters: chapters,
                                    focusOffset: controller.focusOffset,
                                    activeID: $controller.activeAnnotationID,
                                    onSelect: { annotation in
                                        controller.activeAnnotationID = annotation.id
                                        controller.reveal(annotation.range)
                                    },
                                    onDelete: requestDeletion,
                                    onUpdate: { id, note, category in
                                        store.updateAnnotation(id, note: note, category: category)
                                    })
                        .inspectorColumnWidth(min: 240, ideal: 300, max: 420)
                }
        }
        .navigationTitle(document.title)
        .toolbar {
            ToolbarItem(placement: .navigation) {
                Button(action: onClose) { Label("書架", systemImage: "chevron.left") }
                    .help("回到書架")
            }
            ToolbarItem(placement: .primaryAction) {
                Button { showAnnotations.toggle() } label: { Label("註釋", systemImage: "sidebar.right") }
                    .help("顯示／隱藏註釋欄")
            }
        }
        .onChange(of: controller.visibleOffset) { _, offset in
            store.updateReadingPosition(document.id, offset: offset)
        }
        .onAppear {
            controller.onCreateAnnotation = { range, note, category in
                store.addAnnotation(documentId: document.id, range: range, note: note, category: category)?.id
            }
            controller.onDeleteAnnotation = { requestDeletion([$0]) }
        }
        .confirmationDialog(pendingDeletion.count > 1 ? "刪除 \(pendingDeletion.count) 則註釋？" : "刪除這則註釋？",
                            isPresented: Binding(get: { !pendingDeletion.isEmpty },
                                                 set: { if !$0 { pendingDeletion = [] } })) {
            Button("刪除", role: .destructive) {
                deleteAnnotations(pendingDeletion)
                pendingDeletion = []
            }
            .keyboardShortcut(.defaultAction)
        } message: {
            Text("此操作無法復原。")
        }
    }

    @ViewBuilder
    private var chapterList: some View {
        if chapters.isEmpty {
            Text("無章節")
                .font(.callout)
                .foregroundStyle(.tertiary)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            List(chapters, selection: Binding(
                get: { currentChapterID },
                set: { id in
                    if let chapter = chapters.first(where: { $0.id == id }) {
                        controller.scrollToTop(of: chapter.range.location)
                    }
                }
            )) { chapter in
                Text(chapter.title)
                    .font(ReaderTheme.uiFont(13))
                    .tag(chapter.id)
            }
        }
    }

    /// 所有刪除（右側欄右鍵、Delete 鍵、原文右鍵）都先經過確認視窗。
    private func requestDeletion(_ ids: Set<UUID>) {
        if !ids.isEmpty { pendingDeletion = ids }
    }

    private func deleteAnnotations(_ ids: Set<UUID>) {
        if let active = controller.activeAnnotationID, ids.contains(active) { controller.activeAnnotationID = nil }
        store.deleteAnnotations(ids)
    }
}

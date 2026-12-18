import SwiftUI

enum AnnotationPanelMode: String, CaseIterable, Identifiable {
    case follow = "隨文"
    case overview = "全篇總覽"
    var id: String { rawValue }
}

/// 右側註釋欄。「隨文」顯示目前章節的註釋並隨游標／點擊自動捲動；「全篇總覽」依章節列出全部註釋。
/// 點一下選取（⇧ 連續、⌘ 不連續多選），右鍵刪除或編輯。
struct AnnotationPanel: View {
    let annotations: [Annotation]
    let chapters: [Chapter]
    let focusOffset: Int
    @Binding var activeID: UUID?
    let onSelect: (Annotation) -> Void
    let onDelete: (Set<UUID>) -> Void
    let onUpdate: (UUID, String, AnnotationCategory) -> Void

    @State private var mode: AnnotationPanelMode = .follow
    @State private var selection = Set<UUID>()
    @State private var editing: Annotation?
    @State private var hiddenCategories = Set<AnnotationCategory>()

    var body: some View {
        VStack(spacing: 0) {
            Picker("模式", selection: $mode) {
                ForEach(AnnotationPanelMode.allCases) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .padding(12)

            if annotations.isEmpty {
                ContentUnavailableView("尚無註釋", systemImage: "highlighter",
                                       description: Text("在原文中反白選取文字即可新增。"))
            } else {
                list
            }
        }
        .frame(maxHeight: .infinity, alignment: .top)
        .onChange(of: selection) { _, ids in
            if ids.count == 1, let id = ids.first, id != activeID,
               let annotation = annotations.first(where: { $0.id == id }) {
                onSelect(annotation)
            }
        }
        .onChange(of: activeID) { _, id in
            if let id {
                if !selection.contains(id) { selection = [id] }
            } else if selection.count == 1 {
                selection = []
            }
        }
        .onChange(of: annotations.map(\.id)) { _, ids in
            selection.formIntersection(ids)  // 移除已刪除的選取
        }
        .sheet(item: $editing) { annotation in
            QuickAnnotationView(selectedText: annotation.selectedText, note: annotation.note,
                                category: annotation.category) { note, category in
                onUpdate(annotation.id, note, category)
                editing = nil
            } onCancel: {
                editing = nil
            }
            .padding(8)
        }
    }

    // MARK: List

    private func chapterIndex(for offset: Int) -> Int? {
        chapters.lastIndex { $0.range.location <= offset }
    }

    private var currentChapterAnnotations: [Annotation] {
        guard !chapters.isEmpty else { return annotations }
        let index = chapterIndex(for: focusOffset)
        return annotations.filter { chapterIndex(for: $0.rangeLocation) == index }
    }

    /// 隨文模式的自動捲動目標：被點擊的註釋，否則為游標位置之後最近的一則。
    private var scrollTarget: UUID? {
        if let activeID { return activeID }
        guard mode == .follow else { return nil }
        let list = currentChapterAnnotations
        return (list.first { NSMaxRange($0.range) >= focusOffset } ?? list.last)?.id
    }

    private func sectionTitle(_ index: Int?) -> String {
        guard let index, chapters.indices.contains(index) else { return chapters.isEmpty ? "" : "（章節前）" }
        return chapters[index].title
    }

    private var list: some View {
        ScrollViewReader { proxy in
            List(selection: $selection) {
                switch mode {
                case .follow:
                    let items = currentChapterAnnotations
                    Section {
                        cards(items)
                        if items.isEmpty {
                            Text("本章尚無註釋").font(.callout).foregroundStyle(.tertiary)
                                .selectionDisabled()
                        }
                    } header: {
                        sectionHeader(sectionTitle(chapterIndex(for: focusOffset)))
                    }
                case .overview:
                    let visible = annotations.filter { !hiddenCategories.contains($0.category) }
                    let groups = Dictionary(grouping: visible) { chapterIndex(for: $0.rangeLocation) ?? -1 }
                    categoryFilter
                    ForEach(groups.keys.sorted(), id: \.self) { key in
                        Section {
                            cards(groups[key] ?? [])
                        } header: {
                            sectionHeader(sectionTitle(key >= 0 ? key : nil))
                        }
                    }
                }
            }
            .listStyle(.sidebar)
            .contextMenu(forSelectionType: UUID.self) { ids in
                if !ids.isEmpty {
                    Button("刪除", role: .destructive) { delete(ids) }
                    Divider()
                    Button("編輯") { editing = annotations.first { $0.id == ids.first } }
                        .disabled(ids.count != 1)
                }
            } primaryAction: { ids in
                if ids.count == 1 { editing = annotations.first { $0.id == ids.first } }
            }
            .onDeleteCommand { if !selection.isEmpty { delete(selection) } }
            .onChange(of: scrollTarget) { _, id in
                if let id { withAnimation(.easeOut(duration: 0.2)) { proxy.scrollTo(id, anchor: .top) } }
            }
            .onAppear { if let id = scrollTarget { proxy.scrollTo(id, anchor: .top) } }
        }
    }

    private func cards(_ items: [Annotation]) -> some View {
        ForEach(items) { AnnotationCard(annotation: $0) }
    }

    private func sectionHeader(_ title: String) -> some View {
        Text(title)
            .font(ReaderTheme.uiFont(13, weight: .semibold))
            .foregroundStyle(.secondary)
    }

    /// 類別篩選：實心圓＝顯示，空心圓＝隱藏。
    private var categoryFilter: some View {
        HStack(spacing: 14) {
            ForEach(AnnotationCategory.allCases) { category in
                let shown = !hiddenCategories.contains(category)
                Button {
                    if shown { hiddenCategories.insert(category) } else { hiddenCategories.remove(category) }
                } label: {
                    HStack(spacing: 5) {
                        ZStack {
                            Circle().strokeBorder(category.color, lineWidth: 1.5)
                            if shown { Circle().fill(category.color) }
                        }
                        .frame(width: 13, height: 13)
                        Text(category.rawValue)
                            .font(ReaderTheme.uiFont(13))
                            .foregroundStyle(shown ? .primary : .secondary)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(shown ? "隱藏「\(category.rawValue)」" : "顯示「\(category.rawValue)」")
            }
        }
        .padding(.vertical, 4)
        .selectionDisabled()
    }

    /// 交由上層確認後才實際刪除。
    private func delete(_ ids: Set<UUID>) { onDelete(ids) }
}

/// 註釋卡片：分類、原文（灰色小字）在上，筆記在下。
struct AnnotationCard: View {
    let annotation: Annotation

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Circle().fill(annotation.category.color).frame(width: 7, height: 7)
                Text(annotation.selectedText)
                    .font(ReaderTheme.uiFont(12))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
            if !annotation.note.isEmpty {
                Text(markdown(annotation.note))
                    .font(ReaderTheme.textFont(14.5))
                    .lineSpacing(3)
                    .lineLimit(nil)  // sidebar 樣式的 List 預設只顯示一行
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.vertical, 6)
        .tag(annotation.id)
        .id(annotation.id)
    }
}

func markdown(_ source: String) -> AttributedString {
    (try? AttributedString(markdown: source, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)))
        ?? AttributedString(source)
}

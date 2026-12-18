import AppKit
import SwiftUI

/// 唯讀原文 + Stand-off 註釋高亮。直向捲動，選取後於游標旁彈出快速註釋。
struct AnnotatedTextView: NSViewRepresentable {
    let text: String
    let chapters: [Chapter]
    let annotations: [Annotation]
    let activeAnnotationID: UUID?
    let markStyles: [AnnotationCategory: MarkStyle]
    let initialOffset: Int
    let controller: ReaderController

    func makeCoordinator() -> AnnotatedTextCoordinator {
        AnnotatedTextCoordinator(text: text, chapters: chapters, controller: controller)
    }

    func makeNSView(context: Context) -> NSScrollView {
        let coordinator = context.coordinator
        controller.engine = coordinator
        coordinator.restore(offset: initialOffset)
        return coordinator.scrollView
    }

    func updateNSView(_ view: NSScrollView, context: Context) {
        context.coordinator.apply(annotations, active: activeAnnotationID, styles: markStyles)
    }
}

@MainActor
final class AnnotatedTextCoordinator: NSObject, NSTextViewDelegate, NSPopoverDelegate {
    let storage: NSTextStorage
    let layoutManager = NSLayoutManager()
    let textView: ReaderTextView
    let scrollView = NSScrollView()
    private weak var controller: ReaderController?

    private var annotations: [Annotation] = []
    private var activeID: UUID?
    private var popover: NSPopover?

    init(text: String, chapters: [Chapter], controller: ReaderController) {
        self.controller = controller
        storage = NSTextStorage(attributedString: ReaderTheme.attributed(text, chapters: chapters))
        storage.addLayoutManager(layoutManager)
        let container = NSTextContainer(size: NSSize(width: 0, height: CGFloat.greatestFiniteMagnitude))
        container.widthTracksTextView = true
        container.lineFragmentPadding = 0
        layoutManager.addTextContainer(container)
        textView = ReaderTextView(frame: .zero, textContainer: container)
        super.init()

        textView.coordinator = self
        textView.delegate = self
        textView.isEditable = false
        textView.isSelectable = true
        textView.drawsBackground = false
        textView.minSize = .zero
        textView.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: .greatestFiniteMagnitude)
        textView.isVerticallyResizable = true
        textView.isHorizontallyResizable = false
        textView.autoresizingMask = [.width]
        textView.selectedTextAttributes = [.backgroundColor: NSColor.white.withAlphaComponent(0.2)]

        scrollView.documentView = textView
        scrollView.hasVerticalScroller = true
        scrollView.autohidesScrollers = true
        scrollView.drawsBackground = true
        scrollView.backgroundColor = ReaderTheme.background
        scrollView.contentView.postsBoundsChangedNotifications = true
        NotificationCenter.default.addObserver(self, selector: #selector(boundsDidChange),
                                               name: NSView.boundsDidChangeNotification,
                                               object: scrollView.contentView)
    }

    // MARK: Position

    private func characterIndex(atContainerPoint point: NSPoint) -> Int? {
        guard let container = textView.textContainer, layoutManager.numberOfGlyphs > 0 else { return nil }
        let glyph = layoutManager.glyphIndex(for: point, in: container)
        return layoutManager.characterIndexForGlyph(at: glyph)
    }

    @objc private func boundsDidChange() {
        let top = scrollView.contentView.bounds.minY - textView.textContainerOrigin.y + 4
        if let index = characterIndex(atContainerPoint: NSPoint(x: 1, y: max(0, top))) {
            controller?.engineDidScroll(topOffset: index)
        }
    }

    private func rect(for range: NSRange) -> NSRect? {
        guard let container = textView.textContainer, NSMaxRange(range) <= storage.length else { return nil }
        layoutManager.ensureLayout(for: container)
        let glyphs = layoutManager.glyphRange(forCharacterRange: range, actualCharacterRange: nil)
        var rect = layoutManager.boundingRect(forGlyphRange: glyphs, in: container)
        rect.origin.x += textView.textContainerOrigin.x
        rect.origin.y += textView.textContainerOrigin.y
        return rect
    }

    func restore(offset: Int) {
        DispatchQueue.main.async { [weak self] in
            guard let self, offset > 0 else { return }
            self.textView.updateColumnInsets()
            self.scroll(toTopOf: offset)
        }
    }

    func scroll(toTopOf location: Int) {
        guard storage.length > 0,
              let rect = rect(for: NSRange(location: min(location, storage.length - 1), length: 1)) else { return }
        textView.scroll(NSPoint(x: 0, y: max(0, rect.minY - 24)))
    }

    /// 若範圍不在視野內則捲至中央，並短暫閃示。
    func reveal(_ range: NSRange) {
        guard let rect = rect(for: range) else { return }
        let visible = scrollView.contentView.bounds
        if !visible.insetBy(dx: 0, dy: 40).contains(rect) {
            textView.scroll(NSPoint(x: 0, y: max(0, rect.midY - visible.height / 2)))
        }
        textView.showFindIndicator(for: range)
    }

    // MARK: Annotations（只改顯示屬性，不動原文）

    private var styles: [AnnotationCategory: MarkStyle] = [:]

    func apply(_ newValue: [Annotation], active: UUID?, styles newStyles: [AnnotationCategory: MarkStyle]) {
        guard newValue != annotations || active != activeID || newStyles != styles else { return }
        annotations = newValue
        activeID = active
        styles = newStyles
        let full = NSRange(location: 0, length: storage.length)
        storage.beginEditing()
        storage.removeAttribute(.backgroundColor, range: full)
        storage.removeAttribute(.underlineStyle, range: full)
        storage.removeAttribute(.underlineColor, range: full)
        for annotation in newValue where NSMaxRange(annotation.range) <= storage.length {
            let color = annotation.category.nsColor
            let isActive = annotation.id == active
            switch newStyles[annotation.category] ?? .highlighter {
            case .highlighter:
                storage.addAttribute(.backgroundColor, value: color.withAlphaComponent(isActive ? 0.45 : 0.22),
                                     range: annotation.range)
            case .underline:
                storage.addAttributes([
                    .underlineStyle: NSUnderlineStyle.thick.rawValue,
                    .underlineColor: color,
                ], range: annotation.range)
                if isActive {
                    storage.addAttribute(.backgroundColor, value: color.withAlphaComponent(0.2), range: annotation.range)
                }
            }
        }
        storage.endEditing()
    }

    func annotation(at index: Int) -> Annotation? {
        annotations.last { NSLocationInRange(index, $0.range) }
    }

    // MARK: Mouse

    func didFinishMouseSelection(clickedIndex: Int?) {
        let selection = textView.selectedRange()
        if selection.length > 0 {
            presentQuickAnnotation(for: selection)
        } else {
            let offset = clickedIndex ?? selection.location
            controller?.engineDidClick(at: offset, annotation: clickedIndex.flatMap { annotation(at: $0)?.id })
        }
    }

    // MARK: Quick annotation popover

    /// 輸入框空白時，點擊外側即關閉；一旦有內容，只在 ⌘↩ 儲存或 Esc 放棄時關閉，
    /// 且開著時新的選取不會取代它，只把焦點帶回工具列。
    func presentQuickAnnotation(for range: NSRange) {
        if let popover, popover.isShown {
            popover.contentViewController?.view.window?.makeKey()
            return
        }
        let selectedText = (storage.string as NSString).substring(with: range)
        let glyphs = layoutManager.glyphRange(forCharacterRange: range, actualCharacterRange: nil)
        guard let container = textView.textContainer, glyphs.length > 0 else { return }
        // 錨定在選取範圍最後一個字旁。
        var anchor = layoutManager.boundingRect(forGlyphRange: NSRange(location: NSMaxRange(glyphs) - 1, length: 1),
                                                in: container)
        anchor.origin.x += textView.textContainerOrigin.x
        anchor.origin.y += textView.textContainerOrigin.y

        let popover = NSPopover()
        popover.behavior = .transient
        popover.animates = false
        popover.delegate = self
        popoverNoteIsEmpty = true
        let content = QuickAnnotationView(selectedText: selectedText) { [weak self, weak popover] note, category in
            guard let self else { return }
            let id = self.controller?.onCreateAnnotation?(range, note, category)
            self.closePopover()
            self.textView.setSelectedRange(NSRange(location: NSMaxRange(range), length: 0))
            self.controller?.engineDidClick(at: range.location, annotation: id)
        } onCancel: { [weak self] in
            self?.closePopover()
        } onEmptyChange: { [weak self, weak popover] empty in
            self?.popoverNoteIsEmpty = empty
            popover?.behavior = empty ? .transient : .applicationDefined
        }
        let hosting = NSHostingController(rootView: content)
        hosting.sizingOptions = [.preferredContentSize]  // 輸入框長高時 popover 跟著變大
        popover.contentViewController = hosting
        popover.show(relativeTo: anchor, of: textView, preferredEdge: .maxY)
        self.popover = popover
    }

    private var popoverNoteIsEmpty = true

    /// 有內容時拒絕因點擊外側而關閉（⌘↩、Esc 走 closePopover，不經過這裡）。
    func popoverShouldClose(_ popover: NSPopover) -> Bool { popoverNoteIsEmpty }

    func popoverDidClose(_ notification: Notification) {
        if (notification.object as? NSPopover) === popover { popover = nil }
    }

    func closePopover() {
        popover?.close()
        popover = nil
    }

    func requestAnnotationFromMenu() {
        let range = textView.selectedRange()
        if range.length > 0 { presentQuickAnnotation(for: range) }
    }

    func deleteAnnotation(_ id: UUID) { controller?.onDeleteAnnotation?(id) }
}

/// 單欄置中的唯讀文字視圖。
final class ReaderTextView: NSTextView {
    weak var coordinator: AnnotatedTextCoordinator?

    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        updateColumnInsets()
    }

    func updateColumnInsets() {
        let horizontal = max(48, floor((bounds.width - ReaderTheme.maxColumnWidth) / 2))
        let inset = NSSize(width: horizontal, height: 64)
        if textContainerInset != inset { textContainerInset = inset }
    }

    private func characterIndex(at event: NSEvent) -> Int? {
        guard let layoutManager, let textContainer, layoutManager.numberOfGlyphs > 0 else { return nil }
        let point = convert(event.locationInWindow, from: nil)
        let local = NSPoint(x: point.x - textContainerOrigin.x, y: point.y - textContainerOrigin.y)
        let glyph = layoutManager.glyphIndex(for: local, in: textContainer)
        let rect = layoutManager.boundingRect(forGlyphRange: NSRange(location: glyph, length: 1), in: textContainer)
        guard rect.contains(local) else { return nil }
        return layoutManager.characterIndexForGlyph(at: glyph)
    }

    /// 離開閱讀器時一併關閉工具列，避免殘留。
    override func viewWillMove(toWindow newWindow: NSWindow?) {
        super.viewWillMove(toWindow: newWindow)
        if newWindow == nil { coordinator?.closePopover() }
    }

    override func mouseDown(with event: NSEvent) {
        let index = characterIndex(at: event)
        super.mouseDown(with: event)  // 追蹤拖曳選取直到放開
        coordinator?.didFinishMouseSelection(clickedIndex: index)
    }

    override func menu(for event: NSEvent) -> NSMenu? {
        let menu = super.menu(for: event) ?? NSMenu()
        var items: [NSMenuItem] = []
        if selectedRange().length > 0 {
            let add = NSMenuItem(title: "新增註釋…", action: #selector(addAnnotation), keyEquivalent: "")
            add.target = self
            items.append(add)
        }
        if let index = characterIndex(at: event), let hit = coordinator?.annotation(at: index) {
            let delete = NSMenuItem(title: "刪除註釋「\(hit.selectedText)」",
                                    action: #selector(deleteAnnotation(_:)), keyEquivalent: "")
            delete.target = self
            delete.representedObject = hit.id
            items.append(delete)
        }
        if !items.isEmpty {
            items.append(.separator())
            for (i, item) in items.enumerated() { menu.insertItem(item, at: i) }
        }
        return menu
    }

    @objc private func addAnnotation() { coordinator?.requestAnnotationFromMenu() }

    @objc private func deleteAnnotation(_ sender: NSMenuItem) {
        if let id = sender.representedObject as? UUID { coordinator?.deleteAnnotation(id) }
    }
}

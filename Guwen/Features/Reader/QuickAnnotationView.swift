import AppKit
import SwiftUI

/// 選取後浮現的極簡註釋工具列：分類色點 + 輸入框，⌘↩ 儲存、esc 取消。
struct QuickAnnotationView: View {
    let selectedText: String
    let onSave: (String, AnnotationCategory) -> Void
    let onCancel: () -> Void
    /// 輸入內容是否為空的變化通知（決定點擊外側能否關閉）。
    var onEmptyChange: ((Bool) -> Void)? = nil

    @State private var category: AnnotationCategory
    @State private var note: String
    @FocusState private var focused: Bool
    @State private var windowRef = WindowRef()

    init(selectedText: String, note: String = "", category: AnnotationCategory = .meaning,
         onSave: @escaping (String, AnnotationCategory) -> Void, onCancel: @escaping () -> Void,
         onEmptyChange: ((Bool) -> Void)? = nil) {
        self.selectedText = selectedText
        self.onEmptyChange = onEmptyChange
        self.onSave = onSave
        self.onCancel = onCancel
        _note = State(initialValue: note)
        _category = State(initialValue: category)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 4) {
                ForEach(Array(AnnotationCategory.allCases.enumerated()), id: \.element) { index, item in
                    Button { category = item } label: {
                        HStack(spacing: 5) {
                            Circle().fill(item.color).frame(width: 9, height: 9)
                            Text(item.rawValue).font(.system(size: 12))
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Capsule().fill(item.color.opacity(category == item ? 0.28 : 0)))
                        .foregroundStyle(category == item ? .primary : .secondary)
                    }
                    .buttonStyle(.plain)
                    .keyboardShortcut(KeyEquivalent(Character("\(index + 1)")), modifiers: .command)
                }
            }

            TextField("註釋…", text: $note, axis: .vertical)
                .textFieldStyle(.plain)
                .font(ReaderTheme.textFont(14))
                .lineLimit(nil)  // 隨內容長高，不在框內捲動
                .focused($focused)
                .onChange(of: note.isEmpty) { _, empty in onEmptyChange?(empty) }

            HStack {
                Text("「\(selectedText)」")
                    .font(ReaderTheme.uiFont(12))
                    .foregroundStyle(.tertiary)
                    .lineLimit(1)
                Spacer()
                Text("⌘↩ 儲存").font(.system(size: 11)).foregroundStyle(.tertiary)
            }
        }
        .padding(12)
        .frame(width: 300)
        .background {
            Button("儲存", action: save)
                .keyboardShortcut(.return, modifiers: .command)
                .hidden()
            Button("拷貝", action: copy)
                .keyboardShortcut("c", modifiers: .command)
                .hidden()
        }
        .onExitCommand(perform: onCancel)
        .background(CaretToEnd())
        .background(WindowReader(ref: windowRef))
        .onAppear { focused = true }
    }

    /// ⌘C：輸入框內有選取時複製該段，否則複製原文的選取文字。
    private func copy() {
        if let editor = windowRef.window?.firstResponder as? NSTextView, editor.selectedRange().length > 0 {
            editor.copy(nil)
            return
        }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(selectedText, forType: .string)
    }

    private func save() {
        onSave(note.trimmingCharacters(in: .whitespacesAndNewlines), category)
    }
}

/// macOS 文字欄位取得焦點時會全選內容；焦點落定後改為把游標放在文末。
private struct CaretToEnd: NSViewRepresentable {
    func makeNSView(context: Context) -> Probe { Probe() }
    func updateNSView(_ view: Probe, context: Context) {}

    final class Probe: NSView {
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            guard window != nil else { return }
            for delay in [0.0, 0.05, 0.15] {
                DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
                    guard let editor = self?.window?.firstResponder as? NSTextView else { return }
                    let length = (editor.string as NSString).length
                    // 只處理「整段被全選」的初始狀態，不干擾使用者後續的操作。
                    guard length > 0, editor.selectedRange() == NSRange(location: 0, length: length) else { return }
                    editor.setSelectedRange(NSRange(location: length, length: 0))
                }
            }
        }
    }
}

/// 記錄視圖所在的視窗（不依賴 NSApp.keyWindow）。
private final class WindowRef {
    weak var window: NSWindow?
}

private struct WindowReader: NSViewRepresentable {
    let ref: WindowRef
    func makeNSView(context: Context) -> Probe {
        let probe = Probe()
        probe.ref = ref
        return probe
    }
    func updateNSView(_ view: Probe, context: Context) {}

    final class Probe: NSView {
        var ref: WindowRef?
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            ref?.window = window
        }
    }
}

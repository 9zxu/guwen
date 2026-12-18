import Foundation
import Observation

/// 連接 SwiftUI 閱讀器與 AppKit 文字引擎的橋樑。
@MainActor
@Observable
final class ReaderController {
    @ObservationIgnored weak var engine: AnnotatedTextCoordinator?

    /// 視窗頂端第一個可見字元（用於記錄閱讀位置）。
    private(set) var visibleOffset = 0
    /// 目前關注的位置：最近一次捲動頂端或游標點擊處，用於章節與註釋卡片同步。
    private(set) var focusOffset = 0
    /// 目前高亮（被點擊或選中）的註釋。
    var activeAnnotationID: UUID?

    @ObservationIgnored var onCreateAnnotation: ((NSRange, String, AnnotationCategory) -> UUID?)?
    @ObservationIgnored var onDeleteAnnotation: ((UUID) -> Void)?

    func scrollToTop(of location: Int) { engine?.scroll(toTopOf: location) }
    func reveal(_ range: NSRange) { engine?.reveal(range) }

    // MARK: Engine callbacks（延後一個 runloop，避免在 view update 中改動狀態）

    func engineDidScroll(topOffset: Int) {
        DispatchQueue.main.async { [self] in
            visibleOffset = topOffset
            focusOffset = topOffset
        }
    }

    func engineDidClick(at offset: Int, annotation: UUID?) {
        DispatchQueue.main.async { [self] in
            focusOffset = offset
            activeAnnotationID = annotation
        }
    }
}

import SwiftUI

/// 篇名與預覽的比例版面。設可用寬度為 x：
/// 篇名不超過 a·x，中間留空 c·x，預覽從 (a+c)·x 起、不超過 b·x（a + b + c = 1）。
/// 預覽因此在各列對齊成一欄；兩者以第一行基線對齊。
struct TitlePreviewLayout: Layout {
    var titleFraction: CGFloat = 0.30   // a
    var gapFraction: CGFloat = 0.10     // c
    var previewFraction: CGFloat = 0.60 // b

    private func widths(for total: CGFloat) -> [CGFloat] {
        [total * titleFraction, total * previewFraction]
    }

    private func measure(_ subviews: Subviews, total: CGFloat) -> [(size: CGSize, baseline: CGFloat)] {
        zip(subviews, widths(for: total)).map { subview, width in
            let proposal = ProposedViewSize(width: width, height: nil)
            let size = subview.sizeThatFits(proposal)
            return (size, subview.dimensions(in: proposal)[.firstTextBaseline])
        }
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let total = proposal.width ?? 600
        let metrics = measure(subviews, total: total)
        let ascent = metrics.map(\.baseline).max() ?? 0
        let descent = metrics.map { $0.size.height - $0.baseline }.max() ?? 0
        return CGSize(width: total, height: ascent + descent)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let total = bounds.width
        let metrics = measure(subviews, total: total)
        let ascent = metrics.map(\.baseline).max() ?? 0
        let origins = [bounds.minX, bounds.minX + total * (titleFraction + gapFraction)]
        for (index, subview) in subviews.prefix(2).enumerated() {
            subview.place(at: CGPoint(x: origins[index], y: bounds.minY + ascent - metrics[index].baseline),
                          anchor: .topLeading,
                          proposal: ProposedViewSize(width: widths(for: total)[index], height: nil))
        }
    }
}

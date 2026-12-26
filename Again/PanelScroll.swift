import SwiftUI
import UIKit

/// The scroll rule of the opened set (design a-spec "Scroll rule"), in window coordinates.
enum PanelScroll {
    /// How far the list moves up when something opens (negative: down). A value row above the screen comes
    /// back to the top. Else zero while the panel's bottom can be seen, else the smaller of the overflow and
    /// what would put the value row at the top.
    static func delta(valueTop: CGFloat, bottom: CGFloat, visible: ClosedRange<CGFloat>) -> CGFloat {
        if valueTop < visible.lowerBound - 0.5 { return valueTop - visible.lowerBound }
        guard bottom > visible.upperBound + 0.5 else { return 0 }
        return min(bottom - visible.upperBound, max(0, valueTop - visible.lowerBound))
    }
}

/// Holds the list's scroll position for the panel: the offset to return to when its opened part closes,
/// and where the panel was before it moved to another set.
@MainActor
final class PanelScroller {
    weak var scrollView: UIScrollView?
    /// The panel as last laid out, and whose it is.
    var frame = CGRect.zero
    var frameOwner: UUID?
    /// From the panel's top to its value row.
    var valueOffset: CGFloat = 0
    var calm = false
    /// The offset from before the first opening.
    private var saved: CGFloat?
    private var task: Task<Void, Never>?

    /// What of the list can be seen.
    private var visible: ClosedRange<CGFloat>? {
        guard let sv = scrollView, sv.window != nil else { return nil }
        let r = sv.convert(sv.bounds, to: nil)
        let top = r.minY + sv.adjustedContentInset.top, bottom = r.maxY - sv.adjustedContentInset.bottom
        return bottom > top ? top...bottom : nil
    }

    private func move(to y: CGFloat) {
        guard let sv = scrollView else { return }
        let low = -sv.adjustedContentInset.top
        let high = max(low, sv.contentSize.height - sv.bounds.height + sv.adjustedContentInset.bottom)
        let to = min(max(y, low), high)
        guard abs(to - sv.contentOffset.y) > 0.5 else { return }
        sv.setContentOffset(CGPoint(x: sv.contentOffset.x, y: to), animated: !calm)
    }

    private func apply() {
        guard let sv = scrollView, let visible else { return }
        let d = PanelScroll.delta(valueTop: frame.minY + valueOffset, bottom: frame.maxY, visible: visible)
        if d != 0 { move(to: sv.contentOffset.y + d) }
    }

    /// The opened part changed.
    func content(from old: PanelContent, to new: PanelContent) {
        task?.cancel()
        if new == .none {
            guard let y = saved else { return }
            saved = nil
            task = Task {
                // Once the list has shrunk.
                try? await Task.sleep(for: .milliseconds(60))
                if !Task.isCancelled { move(to: y) }
            }
        } else {
            if old == .none { saved = scrollView?.contentOffset.y }
            task = Task {
                try? await Task.sleep(for: .milliseconds(120))
                if !Task.isCancelled { apply() }
            }
        }
    }

    /// The panel moved to set `owner`: it appears with its top at `anchor`, then the same rule.
    /// `reveal` brings a row that was never laid out into the list.
    func moved(to owner: UUID, anchor: CGFloat?, reveal: @escaping () -> Void) {
        task?.cancel()
        saved = nil
        task = Task {
            try? await Task.sleep(for: .milliseconds(120))
            if Task.isCancelled { return }
            if frameOwner != owner {
                reveal()
                try? await Task.sleep(for: .milliseconds(200))
            }
            guard !Task.isCancelled, frameOwner == owner, let sv = scrollView, let visible else { return }
            var top = anchor ?? frame.minY
            top = min(max(top, visible.lowerBound), max(visible.lowerBound, visible.upperBound - frame.height))
            let shift = frame.minY - top
            move(to: sv.contentOffset.y + shift)
            try? await Task.sleep(for: .milliseconds(calm ? 50 : 350))
            if !Task.isCancelled { apply() }
        }
    }
}

/// Finds the scroll view this sits in.
struct ScrollProbe: UIViewRepresentable {
    let scroller: PanelScroller

    final class Probe: UIView {
        var scroller: PanelScroller?

        override func didMoveToWindow() {
            super.didMoveToWindow()
            find()
        }

        func find() {
            var v = superview
            while let now = v, !(now is UIScrollView) { v = now.superview }
            if let found = v as? UIScrollView { scroller?.scrollView = found }
        }
    }

    func makeUIView(context: Context) -> Probe {
        let v = Probe()
        v.isUserInteractionEnabled = false
        v.scroller = scroller
        return v
    }

    func updateUIView(_ v: Probe, context: Context) {
        v.scroller = scroller
        v.find()
    }
}

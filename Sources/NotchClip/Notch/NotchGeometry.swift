import AppKit

/// Where the notch is on a screen, read from the screen's safe-area and auxiliary menu-bar areas.
/// Macs without a notch get a plain top-centre strip, so the feature still works there.
struct NotchGeometry {
    let screenFrame: CGRect
    /// The cutout itself, in screen coordinates.
    let notch: CGRect
    let hasNotch: Bool

    init(screen: NSScreen) {
        screenFrame = screen.frame
        let topInset = screen.safeAreaInsets.top
        hasNotch = topInset > 0
        if hasNotch,
           let left = screen.auxiliaryTopLeftArea,
           let right = screen.auxiliaryTopRightArea {
            let width = screen.frame.width - left.width - right.width
            let x = screen.frame.minX + left.width
            notch = CGRect(x: x, y: screen.frame.maxY - topInset, width: width, height: topInset)
        } else {
            let width: CGFloat = 200
            let height: CGFloat = 24
            notch = CGRect(x: screen.frame.midX - width / 2, y: screen.frame.maxY - height, width: width, height: height)
        }
    }

    /// The strip the mouse must enter to open the panel: the notch itself, with only a small margin.
    var hoverZone: CGRect {
        notch.insetBy(dx: -8, dy: -2).intersection(screenFrame)
    }

    /// The panel grows out of the notch and is centred on it, flush with the top of the screen.
    func panelFrame(width: CGFloat, height: CGFloat) -> CGRect {
        let maxWidth = min(width, screenFrame.width - 24)
        return CGRect(
            x: notch.midX - maxWidth / 2,
            y: screenFrame.maxY - height,
            width: maxWidth,
            height: height
        )
    }

    /// Height of the black band that sits over the notch, so content starts below it.
    var contentTopInset: CGFloat { max(notch.height, 24) }
}

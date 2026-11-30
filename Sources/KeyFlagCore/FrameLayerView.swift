import AppKit

/// Shows animation frames by swapping its layer's contents. Each frame then costs one
/// Core Animation commit, where setting a status bar button's image costs a relayout and
/// a full redraw of the button. Clicks pass through to the view underneath.
@MainActor
final class FrameLayerView: NSView {
    private var image: NSImage?

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.contentsGravity = .resizeAspect
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    // Never draw through AppKit: the layer's contents are set directly.
    override var wantsUpdateLayer: Bool { true }
    override func updateLayer() {}

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    func show(_ image: NSImage) {
        self.image = image
        guard let layer else { return }
        let scale = window?.backingScaleFactor ?? 2
        CATransaction.begin()
        CATransaction.setDisableActions(true) // no implicit cross-fade between frames
        layer.contentsScale = scale
        layer.contents = image.layerContents(forContentsScale: scale)
        CATransaction.commit()
    }

    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        if let image { show(image) }
    }
}

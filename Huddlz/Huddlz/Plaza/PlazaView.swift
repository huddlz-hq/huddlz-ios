import MetalKit
import SwiftUI

/// A live plaza. It rests when it is out of sight, and holds still for people who ask for less motion.
struct PlazaView: UIViewRepresentable {
    let plaza: Plaza
    var show: Plaza.Show
    /// The part of the view nothing covers, as insets from its edges.
    var clear = EdgeInsets()
    var isPaused = false
    /// Holds a pose instead of moving.
    var isStill = false
    var isCloseUp = false
    /// Called with the point someone taps.
    var onTap: ((CGPoint) -> Void)?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme

    func makeUIView(context: Context) -> PlazaCanvas { PlazaCanvas(plaza: plaza) }

    func updateUIView(_ canvas: PlazaCanvas, context: Context) {
        plaza.hour = PlazaHour(date: .now, isDark: colorScheme == .dark)
        plaza.isCloseUp = isCloseUp
        canvas.holdsStill = reduceMotion || isStill
        canvas.clear = UIEdgeInsets(top: clear.top, left: clear.leading, bottom: clear.bottom, right: clear.trailing)
        canvas.onTap = onTap
        canvas.isUserInteractionEnabled = onTap != nil
        plaza.perform(show)
        canvas.rest(isPaused)
    }

    static func dismantleUIView(_ canvas: PlazaCanvas, coordinator: ()) { canvas.rest(true) }
}

/// Runs a plaza's clock and puts its frames on screen.
final class PlazaCanvas: MTKView, MTKViewDelegate {
    private let plaza: Plaza
    private var last: CFTimeInterval?
    private var resting = false
    private var settledShow: Plaza.Show?
    private var settledHour: PlazaHour?
    private var settledComings = 0
    var clear = UIEdgeInsets.zero { didSet { if oldValue != clear { fit() } } }
    var holdsStill = false { didSet { if oldValue != holdsStill { wake() } } }
    var onTap: ((CGPoint) -> Void)?

    init(plaza: Plaza) {
        self.plaza = plaza
        super.init(frame: .zero, device: PlazaRenderer.shared?.device)
        colorPixelFormat = PlazaRenderer.colors
        depthStencilPixelFormat = PlazaRenderer.depth
        sampleCount = PlazaRenderer.samples
        depthStencilStorageMode = .memoryless
        (layer as? CAMetalLayer)?.colorspace = CGColorSpace(name: CGColorSpace.sRGB)
        preferredFramesPerSecond = 60
        delegate = self
        isAccessibilityElement = false
        accessibilityElementsHidden = true
        addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(tapped)))
        NotificationCenter.default.addObserver(self, selector: #selector(wake), name: .NSProcessInfoPowerStateDidChange, object: nil)
    }

    required init(coder: NSCoder) { fatalError("Plazas are not kept in storyboards.") }

    @objc private func tapped(_ tap: UITapGestureRecognizer) { onTap?(tap.location(in: self)) }

    override func layoutSubviews() {
        super.layoutSubviews()
        fit()
    }

    private func fit() {
        plaza.fit(bounds.size, stage: bounds.inset(by: clear))
        if holdsStill { settledShow = nil }
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        wake()
    }

    func rest(_ resting: Bool) {
        self.resting = resting
        wake()
    }

    /// Low Power Mode saves the battery by drawing half as often.
    @objc private func wake() {
        preferredFramesPerSecond = ProcessInfo.processInfo.isLowPowerModeEnabled ? 30 : 60
        let paused = resting || window == nil
        if paused != isPaused {
            isPaused = paused
            last = nil
        }
    }

    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}

    func draw(in view: MTKView) {
        guard bounds.width > 1, let renderer = PlazaRenderer.shared else { return }
        let now = CACurrentMediaTime()
        if holdsStill {
            guard settledShow != plaza.show || settledHour != plaza.hour || settledComings != plaza.comings else { return }
            plaza.settle()
            (settledShow, settledHour, settledComings) = (plaza.show, plaza.hour, plaza.comings)
        } else {
            // Short steps keep people on their feet when a frame is late.
            var late = min(now - (last ?? now - 1 / 60), 0.1)
            while late > 0.001 {
                let step = min(late, 1 / 30)
                plaza.step(Float(step))
                late -= step
            }
        }
        last = now
        guard let target = currentRenderPassDescriptor, let drawable = currentDrawable, let commands = renderer.draw(plaza, into: target) else { return }
        commands.present(drawable)
        commands.commit()
    }
}

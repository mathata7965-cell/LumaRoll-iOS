import SwiftUI
import MetalKit
import CoreImage

final class MetalPreviewBridge {
    private let lock = NSLock()
    private var latestImage: CIImage?
    weak var metalView: MTKView?

    func pushFrame(_ image: CIImage) {
        lock.lock()
        latestImage = image
        lock.unlock()

        DispatchQueue.main.async { [weak self] in
            self?.metalView?.setNeedsDisplay()
        }
    }

    func popCurrentFrame() -> CIImage? {
        lock.lock()
        let img = latestImage
        lock.unlock()
        return img
    }
}

struct MetalCameraPreview: UIViewRepresentable {
    let bridge: MetalPreviewBridge
    var onTapPoint: ((CGPoint, CGSize) -> Void)?

    func makeCoordinator() -> Coordinator {
        Coordinator(bridge: bridge, onTapPoint: onTapPoint)
    }

    func makeUIView(context: Context) -> MTKView {
        let mtkView = MTKView(frame: .zero, device: FilmColorEngine.shared.mtlDevice)
        mtkView.framebufferOnly = false
        mtkView.enableSetNeedsDisplay = true
        mtkView.isPaused = true
        mtkView.clearColor = MTLClearColor(red: 0.04, green: 0.04, blue: 0.05, alpha: 1.0)
        mtkView.contentMode = .scaleAspectFill
        mtkView.clipsToBounds = true
        mtkView.delegate = context.coordinator

        bridge.metalView = mtkView

        let tapGesture = UITapGestureRecognizer(
            target: context.coordinator,
            action: #selector(Coordinator.handleTap(_:))
        )
        mtkView.addGestureRecognizer(tapGesture)
        return mtkView
    }

    func updateUIView(_ uiView: MTKView, context: Context) {
        context.coordinator.onTapPoint = onTapPoint
        bridge.metalView = uiView
    }

    final class Coordinator: NSObject, MTKViewDelegate {
        private let bridge: MetalPreviewBridge
        private let commandQueue: MTLCommandQueue?
        private let colorSpace = CGColorSpaceCreateDeviceRGB()
        var onTapPoint: ((CGPoint, CGSize) -> Void)?

        init(bridge: MetalPreviewBridge, onTapPoint: ((CGPoint, CGSize) -> Void)?) {
            self.bridge = bridge
            self.commandQueue = FilmColorEngine.shared.mtlDevice?.makeCommandQueue()
            self.onTapPoint = onTapPoint
            super.init()
        }

        @objc func handleTap(_ recognizer: UITapGestureRecognizer) {
            guard let view = recognizer.view else { return }
            let location = recognizer.location(in: view)
            onTapPoint?(location, view.bounds.size)
        }

        func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {
            // Handled dynamically on next draw call
        }

        func draw(in view: MTKView) {
            guard let image = bridge.popCurrentFrame(),
                  let drawable = view.currentDrawable,
                  let commandBuffer = commandQueue?.makeCommandBuffer() else {
                return
            }

            let drawableSize = view.drawableSize
            guard drawableSize.width > 0, drawableSize.height > 0 else { return }

            let sourceExtent = image.extent
            guard sourceExtent.width > 0, sourceExtent.height > 0 else { return }

            let scaleX = drawableSize.width / sourceExtent.width
            let scaleY = drawableSize.height / sourceExtent.height
            let scale = max(scaleX, scaleY)

            let scaledW = sourceExtent.width * scale
            let scaledH = sourceExtent.height * scale
            let translateX = (drawableSize.width - scaledW) * 0.5 - sourceExtent.origin.x * scale
            let translateY = (drawableSize.height - scaledH) * 0.5 - sourceExtent.origin.y * scale

            let transform = CGAffineTransform(scaleX: scale, y: scale)
                .concatenating(CGAffineTransform(translationX: translateX, y: translateY))
            let transformed = image.transformed(by: transform)
            let renderBounds = CGRect(origin: .zero, size: drawableSize)

            FilmColorEngine.shared.ciContext.render(
                transformed,
                to: drawable.texture,
                commandBuffer: commandBuffer,
                bounds: renderBounds,
                colorSpace: colorSpace
            )

            commandBuffer.present(drawable)
            commandBuffer.commit()
        }
    }
}

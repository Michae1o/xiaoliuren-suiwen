import MetalKit
import UIKit

/// 雾气使用预乘透明度。冻结、切肤或退到后台时保存当前相位，恢复时不补算停留时间。
final class XLRRealtimeFog: UIView, MTKViewDelegate {
    // 与 FogShader.metal 的五个 float4 同序，避免 float3 对齐差异。
    private struct Uniforms {
        var resolutionTimeStrength: SIMD4<Float>
        var reliefSeed: SIMD4<Float>
        var color1, color2, color3: SIMD4<Float>
    }

    private var surface: MTKView?
    private var queue: MTLCommandQueue?
    private var uniforms: Uniforms?
    private var skin = "bw"
    var isPreview = false
    private var moving = true
    private var phase = 0.0
    private var seed: Float = 0
    private var previousTick: CFTimeInterval?
    private var phaseKey: String { "xlr-fog-\(skin)-phase" }
    private var seedKey: String { "xlr-fog-\(skin)-seed" }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        previousTick = nil
        guard window != nil else {
            surface?.isPaused = true
            savePhase()
            return
        }
        if surface == nil { setup() }
        loadPhase()
        setNeedsLayout()
        updatePlayback()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard let view = surface, bounds.width > 0, bounds.height > 0 else { return }
        view.frame = bounds
        let size = CGSize(width: max(1, floor(bounds.width * 0.5)), height: max(1, floor(bounds.height * 0.5)))
        guard view.drawableSize != size else { return }
        view.drawableSize = size
        if view.isPaused, window != nil { view.draw() }
    }

    // 切换雾档会重建 MTKView。相同设备、像素格式和着色器可复用编译好的管线。
    private static let pipeline: MTLRenderPipelineState? = {
        guard let device = MTLCreateSystemDefaultDevice(), let library = device.makeDefaultLibrary(),
              let vertex = library.makeFunction(name: "fog_vertex"),
              let fragment = library.makeFunction(name: "fog_fragment") else { return nil }
        let descriptor = MTLRenderPipelineDescriptor()
        descriptor.vertexFunction = vertex
        descriptor.fragmentFunction = fragment
        let color = descriptor.colorAttachments[0]!
        color.pixelFormat = .bgra8Unorm
        color.isBlendingEnabled = true
        color.sourceRGBBlendFactor = .one
        color.sourceAlphaBlendFactor = .one
        color.destinationRGBBlendFactor = .oneMinusSourceAlpha
        color.destinationAlphaBlendFactor = .oneMinusSourceAlpha
        return try? device.makeRenderPipelineState(descriptor: descriptor)
    }()

    static var available: Bool { pipeline != nil }

    private func setup() {
        guard let pipeline = Self.pipeline, let queue = pipeline.device.makeCommandQueue() else { return }
        let view = MTKView(frame: bounds, device: pipeline.device)
        view.isPaused = true
        view.isOpaque = false
        view.isUserInteractionEnabled = false
        view.backgroundColor = .clear
        view.clearColor = MTLClearColorMake(0, 0, 0, 0)
        view.preferredFramesPerSecond = 20
        view.autoResizeDrawable = false

        self.queue = queue
        surface = view
        view.delegate = self
        addSubview(view)
    }

    func configure(withSkin key: String, moving: Bool) {
        let changed = !key.isEmpty && skin != key
        guard changed || self.moving != moving else { return }
        if window != nil && (changed || !moving) { savePhase() }
        if changed { skin = key }
        self.moving = moving
        previousTick = nil
        guard window != nil else { return }
        if changed { loadPhase() }
        updatePlayback()
    }

    private func updatePlayback() {
        surface?.isPaused = !moving
        if !moving { surface?.draw() }
    }

    private func loadPhase() {
        let defaults = UserDefaults.standard
        if !isPreview && defaults.object(forKey: seedKey) == nil {
            defaults.set(Float.random(in: 0...100), forKey: seedKey)
        }
        seed = defaults.float(forKey: seedKey)
        phase = defaults.double(forKey: phaseKey)
        let (c1, c2, c3, strength) = palette
        uniforms = Uniforms(resolutionTimeStrength: SIMD4(0, 0, 0, strength),
                            reliefSeed: SIMD4(1, seed, 0, 0),
                            color1: rgba(c1), color2: rgba(c2), color3: rgba(c3))
    }

    private func savePhase() {
        guard !isPreview, surface != nil else { return }
        UserDefaults.standard.set(phase, forKey: phaseKey)
    }

    private var palette: (UInt32, UInt32, UInt32, Float) {
        switch skin {
        case "glass": return (0xDF9EC4, 0x94B5EB, 0xB497DB, 0.33)
        case "hei":   return (0xACACAC, 0x686868, 0x959595, 0.18)
        case "xuan":  return (0xC0A587, 0xB8AA97, 0xC8B89F, 0.10)
        case "qing":  return (0x639F94, 0x819FB2, 0x729C9B, 0.33)
        case "dou":   return (0xA8746A, 0xB8969D, 0xBD9388, 0.33)
        case "dh":    return (0xA96F53, 0x698D7D, 0x647F99, 0.30)
        case "mg":    return (0xC69A59, 0x577392, 0xAD7955, 0.28)
        default:      return (0x242424, 0xFFFFFF, 0x888888, skin == "bw" ? 0.16 : 0.42)
        }
    }

    private func rgba(_ hex: UInt32) -> SIMD4<Float> {
        SIMD4(Float((hex >> 16) & 255) / 255, Float((hex >> 8) & 255) / 255, Float(hex & 255) / 255, 1)
    }

    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}

    func draw(in view: MTKView) {
        guard let pipeline = Self.pipeline, var u = uniforms, window != nil, !view.bounds.isEmpty,
              UIApplication.shared.applicationState != .background,
              let pass = view.currentRenderPassDescriptor, let drawable = view.currentDrawable,
              let buffer = queue?.makeCommandBuffer(),
              let encoder = buffer.makeRenderCommandEncoder(descriptor: pass) else { return }
        let now = CACurrentMediaTime()
        if moving, let previousTick { phase += now - previousTick }
        previousTick = moving ? now : nil
        u.resolutionTimeStrength.x = Float(view.drawableSize.width)
        u.resolutionTimeStrength.y = Float(view.drawableSize.height)
        u.resolutionTimeStrength.z = Float(phase)
        encoder.setRenderPipelineState(pipeline)
        encoder.setFragmentBytes(&u, length: MemoryLayout<Uniforms>.stride, index: 0)
        encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        encoder.endEncoding()
        buffer.present(drawable)
        buffer.commit()
    }
}

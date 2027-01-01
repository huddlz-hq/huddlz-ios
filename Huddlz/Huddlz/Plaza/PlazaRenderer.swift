import CoreGraphics
import CoreText
import Metal
import simd

/// Draws plazas. One of these serves the whole app, so every view shares the same models.
@MainActor
final class PlazaRenderer {
    static let shared = PlazaRenderer()

    let device: any MTLDevice
    private let queue: any MTLCommandQueue
    private let crowdPipe, propPipe, groundPipe, picturePipe, poolPipe, crowdShadowPipe, propShadowPipe: any MTLRenderPipelineState
    private let solid, painted: any MTLDepthStencilState
    private let person, plainPerson: Model
    private let props: [Model]
    private var shadows: [Int: any MTLTexture] = [:]
    private var pictures: [PlazaPicture: any MTLTexture] = [:]
    private var flats: [UUID: [Flat]] = [:]

    static let colors = MTLPixelFormat.bgra8Unorm_srgb
    static let depth = MTLPixelFormat.depth32Float
    static let samples = 4

    private struct Model {
        let corners: any MTLBuffer
        let order: any MTLBuffer
        let count: Int

        init?(_ shape: PlazaShape, device: any MTLDevice) {
            guard let corners = device.makeBuffer(bytes: shape.corners, length: MemoryLayout<PlazaShape.Corner>.stride * shape.corners.count),
                  let order = device.makeBuffer(bytes: shape.order, length: 2 * shape.order.count) else { return nil }
            (self.corners, self.order, count) = (corners, order, shape.order.count)
        }
    }

    private struct Flat { let corners: any MTLBuffer; let count: Int; let color: Vec3 }

    // These three match their namesakes in PlazaShaders.swift.
    private struct Person { var place, act, pose, coat, hair, skin, leg: Vec4 }
    private struct Prop { var model: float4x4; var color: Vec4 }
    private struct Light {
        var view = matrix_identity_float4x4, shadow = matrix_identity_float4x4
        var way = Vec4.zero, sun = Vec4.zero, sky = Vec4.zero, below = Vec4.zero, ground = Vec4.zero, shade = Vec4.zero
        var glow: (Vec4, Vec4, Vec4, Vec4, Vec4, Vec4, Vec4, Vec4, Vec4, Vec4, Vec4, Vec4) = (.zero, .zero, .zero, .zero, .zero, .zero, .zero, .zero, .zero, .zero, .zero, .zero)
    }

    private init?() {
        guard let device = MTLCreateSystemDefaultDevice(), let queue = device.makeCommandQueue(), let library = try? device.makeLibrary(source: plazaShaders, options: nil) else { return nil }
        (self.device, self.queue) = (device, queue)

        func pipe(_ vertex: String, _ fragment: String?, blend: (from: MTLBlendFactor, to: MTLBlendFactor)? = nil) throws -> any MTLRenderPipelineState {
            let plan = MTLRenderPipelineDescriptor()
            plan.vertexFunction = library.makeFunction(name: vertex)
            plan.depthAttachmentPixelFormat = Self.depth
            if let fragment {
                plan.fragmentFunction = library.makeFunction(name: fragment)
                plan.rasterSampleCount = Self.samples
                let color = plan.colorAttachments[0]!
                color.pixelFormat = Self.colors
                if let blend {
                    color.isBlendingEnabled = true
                    (color.sourceRGBBlendFactor, color.destinationRGBBlendFactor) = blend
                    (color.sourceAlphaBlendFactor, color.destinationAlphaBlendFactor) = (.zero, .one)
                }
            }
            return try device.makeRenderPipelineState(descriptor: plan)
        }
        func stencil(writes: Bool) -> (any MTLDepthStencilState)? {
            let plan = MTLDepthStencilDescriptor()
            plan.depthCompareFunction = .lessEqual
            plan.isDepthWriteEnabled = writes
            return device.makeDepthStencilState(descriptor: plan)
        }
        do {
            crowdPipe = try pipe("personVertex", "litFragment")
            propPipe = try pipe("propVertex", "litFragment")
            groundPipe = try pipe("groundVertex", "groundFragment")
            picturePipe = try pipe("pictureVertex", "pictureFragment", blend: (.one, .oneMinusSourceAlpha))
            poolPipe = try pipe("pictureVertex", "poolFragment", blend: (.one, .one))
            crowdShadowPipe = try pipe("personShadow", nil)
            propShadowPipe = try pipe("propShadow", nil)
        } catch {
            assertionFailure("The plaza's shaders did not build: \(error)")
            return nil
        }
        guard let solid = stencil(writes: true), let painted = stencil(writes: false),
              let person = Model(.person(plain: false), device: device), let plain = Model(.person(plain: true), device: device) else { return nil }
        (self.solid, self.painted, self.person, plainPerson) = (solid, painted, person, plain)
        props = PlazaSet.Shape.allCases.compactMap { Model(.prop($0), device: device) }
        guard props.count == PlazaSet.Shape.allCases.count else { return nil }
    }

    /// Draws one frame into a target with this renderer's formats, then hands back its commands to present and commit.
    func draw(_ plaza: Plaza, into target: MTLRenderPassDescriptor) -> (any MTLCommandBuffer)? {
        let circles = plaza.leaving + (plaza.circle.map { [$0] } ?? [])
        flats = flats.filter { id, _ in circles.contains { $0.id == id } }
        let (things, batches, counts) = gather(plaza, circles)
        let crowd = plaza.people.map { self.person($0) } + (plaza.youAreHere ? [self.person(plaza.you)] : [])
        let fine = plaza.camera.distance < 1100
        var light = light(plaza, circles)
        guard let commands = queue.makeCommandBuffer(),
              let people = device.makeBuffer(bytes: crowd, length: MemoryLayout<Person>.stride * max(crowd.count, 1)),
              let objects = things.isEmpty ? device.makeBuffer(length: 16) : device.makeBuffer(bytes: things, length: MemoryLayout<Prop>.stride * things.count),
              let shadow = shadowMap(fine ? 1536 : 2048) else { return nil }

        func drawSolids(_ encoder: any MTLRenderCommandEncoder, crowdPipe: any MTLRenderPipelineState, propPipe: any MTLRenderPipelineState) {
            encoder.setVertexBytes(&light, length: MemoryLayout<Light>.stride, index: 2)
            encoder.setVertexBuffer(people, offset: 0, index: 1)
            encoder.setRenderPipelineState(crowdPipe)
            let body = fine ? person : plainPerson
            encoder.setVertexBuffer(body.corners, offset: 0, index: 0)
            encoder.drawIndexedPrimitives(type: .triangle, indexCount: body.count, indexType: .uint16, indexBuffer: body.order, indexBufferOffset: 0, instanceCount: crowd.count)
            encoder.setRenderPipelineState(propPipe)
            for (shape, model) in props.enumerated() where counts[shape] > 0 {
                encoder.setVertexBuffer(model.corners, offset: 0, index: 0)
                encoder.setVertexBuffer(objects, offset: batches[shape] * MemoryLayout<Prop>.stride, index: 1)
                encoder.drawIndexedPrimitives(type: .triangle, indexCount: model.count, indexType: .uint16, indexBuffer: model.order, indexBufferOffset: 0, instanceCount: counts[shape])
            }
        }

        let shading = MTLRenderPassDescriptor()
        shading.depthAttachment.texture = shadow
        shading.depthAttachment.loadAction = .clear
        shading.depthAttachment.storeAction = .store
        if let encoder = commands.makeRenderCommandEncoder(descriptor: shading) {
            encoder.setDepthStencilState(solid)
            encoder.setDepthBias(0.0005, slopeScale: 1.5, clamp: 0.01)
            drawSolids(encoder, crowdPipe: crowdShadowPipe, propPipe: propShadowPipe)
            encoder.endEncoding()
        }

        let ground = plaza.look.ground
        target.colorAttachments[0].clearColor = MTLClearColor(red: Double(ground.x), green: Double(ground.y), blue: Double(ground.z), alpha: 1)
        target.colorAttachments[0].loadAction = .clear
        guard let encoder = commands.makeRenderCommandEncoder(descriptor: target) else { return nil }
        encoder.setDepthStencilState(solid)
        encoder.setFragmentBytes(&light, length: MemoryLayout<Light>.stride, index: 2)
        encoder.setFragmentTexture(shadow, index: 0)
        drawSolids(encoder, crowdPipe: crowdPipe, propPipe: propPipe)
        encoder.setRenderPipelineState(groundPipe)
        encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4)

        encoder.setRenderPipelineState(propPipe)
        for circle in circles {
            let grow = PlazaMath.scaling(Vec3(repeating: plaza.growth(of: circle)))
            for flat in paint(circle) {
                var prop = Prop(model: grow, color: Vec4(flat.color.x, flat.color.y, flat.color.z, 1))
                encoder.setVertexBuffer(flat.corners, offset: 0, index: 0)
                encoder.setVertexBytes(&prop, length: MemoryLayout<Prop>.stride, index: 1)
                encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: flat.count)
            }
        }
        encoder.setDepthStencilState(painted)
        drawPictures(encoder, plaza, circles)
        drawPools(encoder, plaza, circles)
        encoder.endEncoding()
        return commands
    }

    // MARK: Gathering what to draw

    private func person(_ p: PlazaPerson) -> Person {
        let coat = p.tint ?? p.coat
        return Person(place: Vec4(p.at.x, p.at.y, p.facing, p.tall), act: Vec4(p.step, p.stride, p.f, p.s), pose: Vec4(p.sit, p.lie, p.up, p.nod),
                      coat: Vec4(coat.x, coat.y, coat.z, p.flare), hair: Vec4(p.hair.x, p.hair.y, p.hair.z, p.haircut),
                      skin: Vec4(p.skin.x, p.skin.y, p.skin.z, 0), leg: Vec4(p.legs.x, p.legs.y, p.legs.z, p.shoe))
    }

    /// Everything standing around, sorted by shape so that each shape is one drawing.
    private func gather(_ plaza: Plaza, _ circles: [Plaza.Circle]) -> (things: [Prop], first: [Int], count: [Int]) {
        var sorted = [[Prop]](repeating: [], count: props.count)
        func collect(_ set: PlazaSet, _ root: float4x4) {
            let nodes = set.nodes.map { node in
                root * PlazaMath.translation(node.position) * PlazaMath.rotation(node.rotation) * PlazaMath.scaling(node.scale)
            }
            for prop in set.props {
                let model = nodes[prop.node] * PlazaMath.translation(prop.position) * PlazaMath.rotation(prop.rotation) * PlazaMath.scaling(prop.scale)
                sorted[prop.shape.rawValue].append(Prop(model: model, color: Vec4(prop.color.x, prop.color.y, prop.color.z, prop.unlit ? 0 : 1)))
            }
        }
        collect(plaza.decor, matrix_identity_float4x4)
        for circle in circles { collect(circle.act.set, PlazaMath.scaling(Vec3(repeating: plaza.growth(of: circle)))) }
        var first: [Int] = [], things: [Prop] = []
        for list in sorted {
            first.append(things.count)
            things += list
        }
        return (things, first, sorted.map(\.count))
    }

    private func light(_ plaza: Plaza, _ circles: [Plaza.Circle]) -> Light {
        let look = plaza.look, camera = plaza.camera
        var light = Light()
        light.view = plaza.viewProjection
        let low = PlazaMath.smooth(camera.tilt / 0.7)
        let reach = PlazaMath.clamp(camera.distance * 0.62, 260, max(300, plaza.reach * 1.15))
        let middle = Vec3(camera.x, 0, camera.z - reach * 0.12 * low)
        light.shadow = PlazaMath.orthographic(reach: reach, near: 200, far: 4200) * PlazaMath.look(from: middle + look.way * 2200, at: middle, up: Vec3(0, 1, 0))
        func four(_ v: Vec3, _ w: Float = 0) -> Vec4 { Vec4(v.x, v.y, v.z, w) }
        (light.way, light.sun, light.sky, light.below) = (four(look.way), four(look.sun), four(look.sky, look.glow), four(look.below))
        (light.ground, light.shade) = (four(look.ground), four(look.shade, look.dark))
        var glows = plaza.lamps.prefix(8).map { Vec4($0.x, $0.y, look.glow * 0.85, 0) }
        for circle in circles where circle.act.glow > 0 {
            glows.append(Vec4(0, 0, look.glow * circle.act.glow * (1 + sin(plaza.time * 13) * 0.06) * plaza.growth(of: circle), 0))
        }
        withUnsafeMutableBytes(of: &light.glow) { bytes in
            let slots = bytes.bindMemory(to: Vec4.self)
            for (i, glow) in glows.prefix(slots.count).enumerated() { slots[i] = glow }
        }
        return light
    }

    private func paint(_ circle: Plaza.Circle) -> [Flat] {
        if let ready = flats[circle.id] { return ready }
        let made = circle.act.set.flats.compactMap { flat -> Flat? in
            let corners = flat.points.map { PlazaShape.Corner(position: Vec4($0.x, flat.y, $0.y, 1), normal: Vec4(0, 1, 0, 0)) }
            return device.makeBuffer(bytes: corners, length: MemoryLayout<PlazaShape.Corner>.stride * corners.count).map { Flat(corners: $0, count: corners.count, color: flat.color) }
        }
        flats[circle.id] = made
        return made
    }

    // MARK: Pictures and lamplight

    private func drawPictures(_ encoder: any MTLRenderCommandEncoder, _ plaza: Plaza, _ circles: [Plaza.Circle]) {
        encoder.setRenderPipelineState(picturePipe)
        let eye = plaza.eye
        let back = normalize(eye.position - eye.target), right = normalize(cross(eye.up, back)), up = cross(back, right)
        func draw(_ picture: PlazaPicture, _ model: float4x4, plain: Bool) {
            guard let texture = texture(picture) else { return }
            var model = model, plain: Float = plain ? 1 : 0
            encoder.setVertexBytes(&model, length: MemoryLayout<float4x4>.stride, index: 0)
            encoder.setFragmentBytes(&plain, length: 4, index: 0)
            encoder.setFragmentTexture(texture, index: 1)
            encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4)
        }
        func facing(_ at: Vec3, _ size: Vec2) -> float4x4 {
            let x = right * size.x, y = -up * size.y
            return float4x4(columns: (Vec4(x.x, x.y, x.z, 0), Vec4(back.x, back.y, back.z, 0), Vec4(y.x, y.y, y.z, 0), Vec4(at.x, at.y, at.z, 1)))
        }
        for circle in circles {
            let size = plaza.growth(of: circle)
            for decal in circle.act.set.decals where decal.grown > 0.02 {
                if decal.standing {
                    draw(decal.picture, facing(decal.position * size, decal.size * decal.grown * size), plain: true)
                } else {
                    let model = PlazaMath.scaling(Vec3(repeating: size)) * PlazaMath.translation(decal.position) * PlazaMath.rotation(Vec3(0, decal.turn, 0)) * PlazaMath.scaling(Vec3(decal.size.x, 1, decal.size.y))
                    draw(decal.picture, model, plain: false)
                }
            }
        }
        if plaza.youAreHere, plaza.showsYourTag {
            let size = Vec2(44, 22) * max(1, plaza.camera.distance / 900)
            let at = Vec3(plaza.you.at.x, 50 * plaza.you.tall + plaza.you.up, plaza.you.at.y) + up * size.y * 0.62
            draw(.bubble("you", 0x18CBD4, 0x1B1503), facing(at, size), plain: true)
        }
    }

    private func drawPools(_ encoder: any MTLRenderCommandEncoder, _ plaza: Plaza, _ circles: [Plaza.Circle]) {
        let glow = plaza.look.glow
        guard glow > 0.01 else { return }
        encoder.setRenderPipelineState(poolPipe)
        func pool(_ at: Vec2, _ size: Float, _ strength: Float) {
            var model = PlazaMath.translation(Vec3(at.x, 1.1, at.y)) * PlazaMath.scaling(Vec3(size, 1, size)), on = strength
            encoder.setVertexBytes(&model, length: MemoryLayout<float4x4>.stride, index: 0)
            encoder.setFragmentBytes(&on, length: 4, index: 0)
            encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4)
        }
        for lamp in plaza.lamps { pool(lamp, 360, glow) }
        for circle in circles where circle.act.glow > 0 {
            pool(.zero, circle.act.r * 4.6 * plaza.growth(of: circle), glow * (1.1 + sin(plaza.time * 13) * 0.06))
        }
    }

    // MARK: Textures

    private func shadowMap(_ size: Int) -> (any MTLTexture)? {
        if let ready = shadows[size] { return ready }
        let plan = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: Self.depth, width: size, height: size, mipmapped: false)
        plan.usage = [.renderTarget, .shaderRead]
        plan.storageMode = .private
        shadows[size] = device.makeTexture(descriptor: plan)
        return shadows[size]
    }

    private func texture(_ picture: PlazaPicture) -> (any MTLTexture)? {
        if let ready = pictures[picture] { return ready }
        guard let image = picture.drawn() else { return nil }
        let plan = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: Self.colors, width: image.width, height: image.height, mipmapped: true)
        plan.usage = .shaderRead
        guard let texture = device.makeTexture(descriptor: plan), let bytes = image.data, let commands = queue.makeCommandBuffer(), let copy = commands.makeBlitCommandEncoder() else { return nil }
        texture.replace(region: MTLRegionMake2D(0, 0, image.width, image.height), mipmapLevel: 0, withBytes: bytes, bytesPerRow: image.bytesPerRow)
        copy.generateMipmaps(for: texture)
        copy.endEncoding()
        commands.commit()
        pictures[picture] = texture
        return texture
    }

    /// A finished frame as a picture.
    func still(of plaza: Plaza, pixels: CGSize) async -> CGImage? {
        let (w, h) = (Int(pixels.width), Int(pixels.height))
        func make(_ format: MTLPixelFormat, samples: Int, shared: Bool) -> (any MTLTexture)? {
            let plan = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: format, width: w, height: h, mipmapped: false)
            plan.usage = .renderTarget
            plan.storageMode = shared ? .shared : .private
            if samples > 1 { (plan.textureType, plan.sampleCount) = (.type2DMultisample, samples) }
            return device.makeTexture(descriptor: plan)
        }
        let target = MTLRenderPassDescriptor()
        guard let result = make(Self.colors, samples: 1, shared: true) else { return nil }
        target.colorAttachments[0].texture = make(Self.colors, samples: Self.samples, shared: false)
        target.colorAttachments[0].resolveTexture = result
        target.colorAttachments[0].storeAction = .multisampleResolve
        target.depthAttachment.texture = make(Self.depth, samples: Self.samples, shared: false)
        target.depthAttachment.loadAction = .clear
        target.depthAttachment.storeAction = .dontCare
        guard let commands = draw(plaza, into: target) else { return nil }
        await withCheckedContinuation { done in
            commands.addCompletedHandler { @Sendable _ in done.resume() }
            commands.commit()
        }
        guard let canvas = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                     bitmapInfo: CGImageAlphaInfo.noneSkipFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue), let data = canvas.data else { return nil }
        result.getBytes(data, bytesPerRow: w * 4, from: MTLRegionMake2D(0, 0, w, h), mipmapLevel: 0)
        return canvas.makeImage()
    }
}

extension PlazaPicture {
    fileprivate func drawn() -> CGContext? {
        let size = switch self {
        case .checks: (128, 128)
        case .pitch: (768, 512)
        case .bubble: (256, 128)
        }
        guard let g = CGContext(data: nil, width: size.0, height: size.1, bitsPerComponent: 8, bytesPerRow: size.0 * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue) else { return nil }
        // Draw with the top at zero.
        g.translateBy(x: 0, y: CGFloat(size.1))
        g.scaleBy(x: 1, y: -1)
        let w = CGFloat(size.0), h = CGFloat(size.1)
        func color(_ hex: UInt32) -> CGColor {
            CGColor(srgbRed: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: 1)
        }
        switch self {
        case .checks(let a, let b, let n):
            for x in 0..<n {
                for y in 0..<n {
                    g.setFillColor(color((x + y) % 2 == 0 ? a : b))
                    g.fill(CGRect(x: CGFloat(x) * w / CGFloat(n), y: CGFloat(y) * h / CGFloat(n), width: w / CGFloat(n) + 1, height: h / CGFloat(n) + 1))
                }
            }
        case .pitch:
            for i in 0..<9 {
                g.setFillColor(color(i % 2 == 0 ? 0x0F8557 : 0x17935F))
                g.fill(CGRect(x: CGFloat(i) * w / 9, y: 0, width: w / 9 + 1, height: h))
            }
            g.setStrokeColor(color(0xFFFFFF))
            g.setLineWidth(6)
            g.stroke(CGRect(x: 3, y: 3, width: w - 6, height: h - 6))
            g.strokeLineSegments(between: [CGPoint(x: w / 2, y: 0), CGPoint(x: w / 2, y: h)])
            g.strokeEllipse(in: CGRect(x: w / 2 - h * 0.17, y: h * 0.33, width: h * 0.34, height: h * 0.34))
            g.stroke(CGRect(x: 3, y: h * 0.27, width: w * 0.12, height: h * 0.46))
            g.stroke(CGRect(x: w * 0.88 - 3, y: h * 0.27, width: w * 0.12, height: h * 0.46))
        case .bubble(let word, let back, let ink):
            g.setFillColor(color(back))
            g.addPath(CGPath(roundedRect: CGRect(x: 6, y: 6, width: 244, height: 88), cornerWidth: 40, cornerHeight: 40, transform: nil))
            g.addLines(between: [CGPoint(x: 80, y: 90), CGPoint(x: 66, y: 124), CGPoint(x: 118, y: 90)])
            g.fillPath(using: .winding)
            let text = NSAttributedString(string: word, attributes: [
                NSAttributedString.Key(kCTFontAttributeName as String): Archivo.font(size: 52, weight: 800, width: 110),
                NSAttributedString.Key(kCTForegroundColorAttributeName as String): color(ink),
            ])
            let line = CTLineCreateWithAttributedString(text), bounds = CTLineGetImageBounds(line, g)
            g.textMatrix = CGAffineTransform(scaleX: 1, y: -1)
            g.textPosition = CGPoint(x: 128 - bounds.width / 2 - bounds.minX, y: 68)
            CTLineDraw(line, g)
        }
        return g
    }
}

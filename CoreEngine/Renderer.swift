import MetalKit
import UIKit

private struct Batch {
    let buffer: MTLBuffer
    let count: Int
    init?(_ mesh: Mesh, device: MTLDevice) {
        count = mesh.v.count
        guard count > 0,
            let b = mesh.v.withUnsafeBytes({ ptr in
                device.makeBuffer(bytes: ptr.baseAddress!, length: ptr.count, options: .storageModeShared)
            })
        else { return nil }
        buffer = b
    }
}
private struct Draw {
    let batch: Batch
    var transform: M4
    var reflect: Bool
    var glass = false
}
enum RenderError: LocalizedError {
    case unavailable(String)
    var errorDescription: String? {
        switch self {
        case .unavailable(let key): return "Не удалось загрузить Metal • " + key
        }
    }
}
@MainActor final class Renderer {
    private let device: MTLDevice, queue: MTLCommandQueue
    private let sky, geometry, canopy, spray, finish: MTLRenderPipelineState
    private let test, read: MTLDepthStencilState
    private var color, depth, reflection, mirrorDepth: MTLTexture?
    private var textures = [MTLTexture]()
    private let city: City
    private let worker = DispatchQueue(label: "dev.hinode.mesh", qos: .userInitiated)
    // Access the cache only from the MTKView/main queue. CPU generation and MTLBuffer
    // allocation may run off-thread because City and its road samples are immutable.
    private var pending = Set<Int>()
    private var latestEye = V3.zero
    private var cache = [Int: Batch](), player = [ObjectIdentifier: Batch]()
    private var lods = [Int: Assembly](), fleet = [Int: Batch]()
    private var painted: Profile?
    private var jets = [Int: Batch]()
    private var extras: Batch?
    private var studio: Batch?
    var firstFrame: (@MainActor (Bool) -> Void)?
    private let gate = DispatchSemaphore(value: 3)
    let rig = Rig()
    var capture: ((UIImage) -> Void)?
    var resolution: Float = 0.82
    init(_ view: MTKView, _ game: Race, progress: @MainActor (Double, String) async -> Void) async throws {
        await progress(0.04, "Запуск Metal")
        guard let gpu = view.device, let queue = gpu.makeCommandQueue(), let lib = gpu.makeDefaultLibrary()
        else {
            throw RenderError.unavailable("GPU / default.metallib")
        }
        device = gpu
        self.queue = queue
        city = City(game.map)
        view.colorPixelFormat = .bgra8Unorm
        view.framebufferOnly = false
        view.depthStencilPixelFormat = .invalid
        func pipeline(_ vertex: String, _ fragment: String, post: Bool = false, alpha: Bool = false) throws
            -> MTLRenderPipelineState
        {
            let d = MTLRenderPipelineDescriptor()
            d.vertexFunction = lib.makeFunction(name: vertex)
            d.fragmentFunction = lib.makeFunction(name: fragment)
            d.depthAttachmentPixelFormat = post ? .invalid : .depth32Float
            let a = d.colorAttachments[0]!
            a.pixelFormat = post ? .bgra8Unorm : .rgba16Float
            if alpha {
                a.isBlendingEnabled = true
                a.sourceRGBBlendFactor = .sourceAlpha
                a.destinationRGBBlendFactor = .oneMinusSourceAlpha
                a.sourceAlphaBlendFactor = .zero
                a.destinationAlphaBlendFactor = .one
            }
            return try gpu.makeRenderPipelineState(descriptor: d)
        }
        await progress(0.16, "Шейдеры и отражения")
        sky = try pipeline("fullscreen", "atmosphere")
        geometry = try pipeline("geometry", "material")
        canopy = try pipeline("geometry", "material", alpha: true)
        spray = try pipeline("spray", "petal", alpha: true)
        finish = try pipeline("fullscreen", "finish", post: true)
        let d = MTLDepthStencilDescriptor()
        d.depthCompareFunction = .lessEqual
        d.isDepthWriteEnabled = true
        guard let ds = gpu.makeDepthStencilState(descriptor: d) else { throw RenderError.unavailable("depth") }
        test = ds
        d.isDepthWriteEnabled = false
        guard let dr = gpu.makeDepthStencilState(descriptor: d) else {
            throw RenderError.unavailable("particles")
        }
        read = dr
        await progress(0.39, "Материалы и текстуры")
        let loader = MTKTextureLoader(device: gpu)
        for file in ["road.jpg", "normal.jpg", "arm.jpg", "atlas.png"] {
            guard let url = Bundle.main.url(forResource: file, withExtension: nil) else {
                throw RenderError.unavailable(file)
            }
            textures.append(
                try await loader.newTexture(
                    URL: url,
                    options: [.SRGB: false, .generateMipmaps: true, .origin: MTKTextureLoader.Origin.topLeft]))
        }
        await progress(0.61, "Мастерская Daikoku")
        if let m = SceneAsset.load("Daikoku") { extras = Batch(m, device: gpu) }
        let room = await Task.detached(priority: .userInitiated) { Studio.build() }.value
        guard let batch = Batch(room, device: gpu) else { throw RenderError.unavailable("Daikoku") }
        studio = batch
        let config = game.profile
        await progress(0.76, config.car.title + "  /  LOD 0")
        let assembly = await Task.detached(priority: .userInitiated) {
            Assembly(config.car, config.tune, 0)
        }.value
        painted = config
        lods[0] = assembly
        for mesh in [assembly.body, assembly.canopy, assembly.front, assembly.rear, assembly.caliper]
        where !mesh.v.isEmpty {
            guard let part = Batch(mesh, device: gpu) else { throw RenderError.unavailable("LOD 0") }
            player[ObjectIdentifier(mesh)] = part
        }
        await progress(0.93, "Первый кадр")
    }
    private func allocate(_ w: Int, _ h: Int) {
        func texture(_ width: Int, _ height: Int, _ depth: Bool) -> MTLTexture? {
            let d = MTLTextureDescriptor.texture2DDescriptor(
                pixelFormat: depth ? .depth32Float : .rgba16Float, width: width, height: height,
                mipmapped: false)
            d.storageMode = .private
            d.usage = depth ? [.renderTarget] : [.renderTarget, .shaderRead]
            return device.makeTexture(descriptor: d)
        }
        if color?.width != w || color?.height != h {
            color = texture(w, h, false)
            depth = texture(w, h, true)
            reflection = texture(w / 2, h / 2, false)
            mirrorDepth = texture(w / 2, h / 2, true)
        }
    }
    private func draws(_ r: Race, _ frame: Frame) -> [Draw] {
        let c = r.car, p = c.position.at(c.height)
        let eye = frame.camera.w.xyz
        var list = [Draw]()
        latestEye = eye
        if r.screen == .garage, let studio {
            list.append(Draw(batch: studio, transform: .pose(p, c.yaw), reflect: true))
        } else {
            for chunk in city.chunks {
                let delta = chunk.center - eye, dist = length(delta)
                if dist > 355 {
                    cache[chunk.index] = nil
                    continue
                }
                if dist > 314 || dot(frame.camera.z.xyz, delta) > 68 { continue }
                if cache[chunk.index] == nil {
                    let key = chunk.index
                    if dist < 102 {
                        cache[key] = Batch(city.build(chunk), device: device)
                    } else if pending.insert(key).inserted {
                        worker.async { [weak self, city, device] in
                            let batch = Batch(city.build(chunk), device: device)
                            DispatchQueue.main.async { [weak self] in
                                guard let self else { return }
                                self.pending.remove(key)
                                if self.cache[key] == nil && length(self.latestEye - chunk.center) < 355 {
                                    self.cache[key] = batch
                                }
                            }
                        }
                    }
                }
                if let b = cache[chunk.index] {
                    list.append(Draw(batch: b, transform: M4(), reflect: dist < 139))
                }
            }
            if let extras, r.district == .garage {
                let q = r.map.point(r.map.total - 242)
                list.append(Draw(batch: extras, transform: .pose(q.offset(46), q.dir.yaw), reflect: true))
            }
        }
        let profile = r.profile
        if painted?.model != profile.model || painted?.tune != profile.tune {
            painted = profile
            player.removeAll()
            lods.removeAll()
        }
        let dist = length(eye - p)
        let lod = dist < 9 ? 0 : (dist < 21 ? 1 : (dist < 70 ? 2 : 3))
        if lods[lod] == nil { lods[lod] = Assembly(profile.car, profile.tune, lod) }
        let slope = r.contact.road.slope * dot(forward(c.yaw), r.contact.road.dir)
        let chassis = M4.pose(p, c.yaw, c.pitch, c.roll)
        let pose = M4.pose(p, c.yaw, slope)
        if let a = lods[lod] {
            for part in a.parts(pose, chassis, steer: c.steer, spin: c.spin) {
                let key = ObjectIdentifier(part.mesh)
                if player[key] == nil { player[key] = Batch(part.mesh, device: device) }
                if let b = player[key] {
                    list.append(
                        Draw(batch: b, transform: part.matrix, reflect: true, glass: part.mesh === a.canopy))
                }
            }
        }
        func other(_ id: Int, _ pos: V3, _ yaw: Float, _ pitch: Float, _ rival: Bool) {
            let d = length(pos - eye)
            if d > 225 || dot(frame.camera.z.xyz, pos - eye) > 7 { return }
            let level = d < 25 ? 1 : (d < 55 ? 2 : 3)
            let key = (id % 5) * 4 + level + (rival ? 20 : 0)
            if fleet[key] == nil {
                var t = Tuning()
                t.paint = 1 + id % 5
                t.wing = rival
                t.rims = 1
                t.decals = rival
                let model: Model = rival ? (id % 2 == 1 ? .vector : .comet) : .kaze
                fleet[key] = Batch(Assembly(model, t, level).merged(), device: device)
            }
            if let b = fleet[key] {
                list.append(Draw(batch: b, transform: .pose(pos, yaw, pitch), reflect: d < 85))
            }
        }
        if r.screen == .garage { return list }
        for a in r.drivers where a.alive { other(a.id, a.p, a.yaw, a.pitch, a.rival) }
        if r.district == .garage {
            for i in 0..<18 {
                let q = r.map.point(r.map.total - 200 - Float(i) * 6)
                other(i, q.offset(q.half + 3.4), q.dir.yaw - 1.42, 0, false)
            }
        }
        if c.flame > 0 && profile.car != .volt {
            let code = profile.model * 2 + (c.boost > 0 ? 1 : 0)
            if jets[code] == nil {
                jets[code] = Batch(Afterfire.plumes(profile.car, nitro: c.boost > 0), device: device)
            }
            if let b = jets[code] {
                let pose = Afterfire.pose(chassis, profile.car, r.time, c.boost)
                list.append(Draw(batch: b, transform: pose, reflect: true))
            }
        }
        if !r.marks.isEmpty {
            let rubber = Surface(0x19191c, 0.76, 0, 0, 9), marks = Mesh()
            for a in r.marks {
                for side: Float in [-1, 1] {
                    let x = forward(a.yaw).right.at(0) * side
                    let center = a.pos + x * 0.83 - forward(a.yaw).at(0) * 1.3
                    let z = forward(a.yaw).at(0) * 0.82, width = x * 0.135
                    marks.quad(
                        center - width - z, center + width - z, center + width + z, center - width + z, rubber,
                        up)
                }
            }
            if let b = Batch(marks, device: device) {
                list.append(Draw(batch: b, transform: M4(), reflect: false))
            }
        }
        return list
    }
    func render(_ view: MTKView, _ r: Race, _ dt: Float) {
        guard let drawable = view.currentDrawable, let cmd = queue.makeCommandBuffer() else { return }
        let target = drawable.texture
        let scale = min(resolution, 1820 / Float(target.width))
        let w = max(4, Int(Float(target.width) * scale)), h = max(4, Int(Float(target.height) * scale))
        allocate(w, h)
        guard let color, let depth, let reflection, let mirrorDepth else {
            firstFrame?(false)
            firstFrame = nil
            return
        }
        guard gate.wait(timeout: .now()) == .success else { return }
        cmd.addCompletedHandler { [gate] _ in gate.signal() }
        var (main, mirror) = rig.frames(r, Float(w) / Float(h), dt)
        let list = draws(r, main)
        func pass(_ output: MTLTexture, _ z: MTLTexture, _ f: inout Frame, _ mirrored: Bool) {
            let p = MTLRenderPassDescriptor()
            let a = p.colorAttachments[0]!
            a.texture = output
            a.loadAction = .clear
            a.storeAction = .store
            p.depthAttachment.texture = z
            p.depthAttachment.loadAction = .clear
            p.depthAttachment.clearDepth = 1
            p.depthAttachment.storeAction = .dontCare
            guard let e = cmd.makeRenderCommandEncoder(descriptor: p) else { return }
            e.label = mirrored ? "Planar reflection" : "Tokyo HDR"
            e.setVertexBytes(&f, length: MemoryLayout<Frame>.stride, index: 1)
            e.setFragmentBytes(&f, length: MemoryLayout<Frame>.stride, index: 1)
            e.setRenderPipelineState(sky)
            e.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
            e.setRenderPipelineState(geometry)
            e.setDepthStencilState(test)
            for i in textures.indices { e.setFragmentTexture(textures[i], index: i) }
            e.setFragmentTexture(mirrored ? textures[0] : reflection, index: 4)
            func submit(_ draw: Draw) {
                var pose = draw.transform
                e.setVertexBuffer(draw.batch.buffer, offset: 0, index: 0)
                e.setVertexBytes(&pose, length: MemoryLayout<M4>.stride, index: 2)
                e.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: draw.batch.count)
            }
            for draw in list where !draw.glass && (!mirrored || draw.reflect) { submit(draw) }
            e.setRenderPipelineState(canopy)
            e.setDepthStencilState(read)
            for draw in list where draw.glass { submit(draw) }
            if !mirrored && r.screen != .garage {
                e.setRenderPipelineState(spray)
                e.setDepthStencilState(read)
                e.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 6, instanceCount: 2230)
            }
            e.endEncoding()
        }
        pass(reflection, mirrorDepth, &mirror, true)
        pass(color, depth, &main, false)
        let p = MTLRenderPassDescriptor()
        p.colorAttachments[0].texture = target
        p.colorAttachments[0].loadAction = .dontCare
        p.colorAttachments[0].storeAction = .store
        if let e = cmd.makeRenderCommandEncoder(descriptor: p) {
            e.setRenderPipelineState(finish)
            e.setFragmentTexture(color, index: 0)
            e.setFragmentBytes(&main, length: MemoryLayout<Frame>.stride, index: 1)
            e.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
            e.endEncoding()
        }
        if let done = capture {
            capture = nil
            let width = target.width, height = target.height, pitch = (width * 4 + 255) / 256 * 256
            if let staging = device.makeBuffer(length: pitch * height, options: .storageModeShared),
                let blit = cmd.makeBlitCommandEncoder()
            {
                blit.copy(
                    from: target, sourceSlice: 0, sourceLevel: 0, sourceOrigin: MTLOrigin(x: 0, y: 0, z: 0),
                    sourceSize: MTLSize(width: width, height: height, depth: 1), to: staging,
                    destinationOffset: 0,
                    destinationBytesPerRow: pitch, destinationBytesPerImage: pitch * height)
                blit.endEncoding()
                cmd.addCompletedHandler { _ in
                    let flags =
                        CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.noneSkipFirst.rawValue
                    guard
                        let ctx = CGContext(
                            data: staging.contents(), width: width, height: height, bitsPerComponent: 8,
                            bytesPerRow: pitch, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: flags),
                        let cg = ctx.makeImage()
                    else { return }
                    DispatchQueue.main.async { done(UIImage(cgImage: cg)) }
                }
            }
        }
        if let complete = firstFrame {
            firstFrame = nil
            cmd.addCompletedHandler { buffer in
                let success = buffer.status == .completed
                DispatchQueue.main.async { complete(success) }
            }
        }
        cmd.present(drawable)
        cmd.commit()
    }
}

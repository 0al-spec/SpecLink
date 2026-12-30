import AppKit
import Metal
import QuartzCore

struct PresentedFrame: Codable, Sendable {
    let media: String
    let positionMS: Int
    let marker: String
    let presentedTime: Double
}

private enum PresentationError: Error {
    case unknownClipOrTime, noDisplay, noDrawable, gpuFailure, notPresented, unreadableMarker
}

/// Two silent, uncompressed test clips. Generate both timelines before any seek.
/// Each frame carries a 16-cell barcode and a human-readable clock.
@MainActor
private enum Fixture {
    static let width = 160
    static let height = 48
    static let stride = width * 4
    static let clips = ["clip-a": 42, "clip-b": 21].mapValues { tag in
        (0...600).map { index in
            var pixels = Data(count: stride * height)
            pixels.withUnsafeMutableBytes { bytes in
                let context = CGContext(
                    data: bytes.baseAddress, width: width, height: height, bitsPerComponent: 8,
                    bytesPerRow: stride, space: CGColorSpaceCreateDeviceRGB(),
                    bitmapInfo: CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.premultipliedFirst.rawValue
                )!
                context.setFillColor(red: 0.05, green: 0.09, blue: 0.15, alpha: 1)
                context.fill(CGRect(x: 0, y: 0, width: width, height: height))
                let word = tag << 10 | index
                context.setFillColor(gray: 1, alpha: 1)
                for bit in 0..<16 where word & (1 << (15 - bit)) != 0 {
                    context.fill(CGRect(x: bit * 10, y: 40, width: 10, height: 8))
                }
                NSGraphicsContext.saveGraphicsState()
                NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
                let clock = String(format: "%02d:%02d.%d", index / 600, index / 10 % 60, index % 10)
                let label = (tag == 42 ? "A  " : "B  ") + clock
                label.draw(at: NSPoint(x: 10, y: 9), withAttributes: [
                    .font: NSFont.monospacedDigitSystemFont(ofSize: 19, weight: .medium),
                    .foregroundColor: NSColor.white
                ])
                NSGraphicsContext.restoreGraphicsState()
            }
            return pixels
        }
    }

    static func decode(_ buffer: MTLBuffer, time: Double) throws -> PresentedFrame {
        let pixels = buffer.contents().assumingMemoryBound(to: UInt8.self)
        let marker = (0..<16).map { pixels[4 * stride + ($0 * 10 + 5) * 4] > 127 ? "1" : "0" }.joined()
        guard let word = Int(marker, radix: 2), word & 1023 <= 600,
              let clip = [42: "clip-a", 21: "clip-b"][word >> 10] else {
            throw PresentationError.unreadableMarker
        }
        return PresentedFrame(media: clip, positionMS: (word & 1023) * 100, marker: marker, presentedTime: time)
    }
}

@MainActor
final class Presentation {
    static let shared = Presentation()
    private let window: NSPanel
    private let queue: MTLCommandQueue?

    private init() {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        app.finishLaunching()
        let rect = NSRect(x: 0, y: 0, width: Fixture.width, height: Fixture.height)
        window = NSPanel(contentRect: rect, styleMask: [.borderless, .nonactivatingPanel],
                         backing: .buffered, defer: false)
        window.ignoresMouseEvents = true
        window.hasShadow = false
        window.level = .floating
        window.hidesOnDeactivate = false
        let device = MTLCreateSystemDefaultDevice()
        queue = device?.makeCommandQueue()
        window.contentView?.wantsLayer = true
    }

    func present(media: String, startMS: Int, frameCount: Int = 3) throws -> PresentedFrame {
        guard let screen = NSScreen.main, let queue, let view = window.contentView else {
            throw PresentationError.noDisplay
        }
        let start = startMS / 100
        guard (0...60000).contains(startMS), let clip = Fixture.clips[media],
              (1...(clip.count - start)).contains(frameCount) else {
            throw PresentationError.unknownClipOrTime
        }
        // A fresh layer cannot redisplay a previous session's last drawable.
        let surface = CAMetalLayer()
        surface.device = queue.device
        surface.framebufferOnly = false
        surface.pixelFormat = .bgra8Unorm
        surface.frame = view.bounds
        surface.drawableSize = surface.frame.size
        view.layer?.addSublayer(surface)
        window.setFrameOrigin(NSPoint(x: screen.visibleFrame.minX + 12, y: screen.visibleFrame.minY + 12))
        window.orderFrontRegardless()
        defer {
            window.orderOut(nil)
            surface.removeFromSuperlayer()
        }
        CATransaction.flush()
        let until = Date(timeIntervalSinceNow: 1)
        while !window.occlusionState.contains(.visible), until.timeIntervalSinceNow > 0,
              let event = NSApp.nextEvent(matching: .any, until: until, inMode: .default, dequeue: true) {
            NSApp.sendEvent(event)
        }
        guard window.occlusionState.contains(.visible) else { throw PresentationError.notPresented }
        // The compositor may drop the first drawable while attaching the layer.
        // Retry the same pixels only on an explicit zero-time presentation callback.
        let initial = try show(clip[start], queue: queue, surface: surface)
        let first = try initial ?? show(clip[start], queue: queue, surface: surface)
        guard let first else { throw PresentationError.notPresented }
        for pixels in clip.dropFirst(start + 1).prefix(frameCount - 1) {
            RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.1))
            guard try show(pixels, queue: queue, surface: surface) != nil else {
                throw PresentationError.notPresented
            }
        }
        if frameCount == 1 {
            RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.1))
        }
        return first
    }

    private func show(_ pixels: Data, queue: MTLCommandQueue, surface: CAMetalLayer) throws -> PresentedFrame? {
        guard let drawable = surface.nextDrawable(), let command = queue.makeCommandBuffer(),
              let upload = pixels.withUnsafeBytes({ bytes in
                  queue.device.makeBuffer(bytes: bytes.baseAddress!, length: bytes.count, options: .storageModeShared)
              }),
              let readback = queue.device.makeBuffer(length: pixels.count, options: .storageModeShared),
              let blit = command.makeBlitCommandEncoder() else { throw PresentationError.noDrawable }
        let size = MTLSize(width: Fixture.width, height: Fixture.height, depth: 1)
        blit.copy(from: upload, sourceOffset: 0, sourceBytesPerRow: Fixture.stride,
                  sourceBytesPerImage: pixels.count, sourceSize: size, to: drawable.texture,
                  destinationSlice: 0, destinationLevel: 0, destinationOrigin: .init())
        // Observe exactly the texture submitted to the compositor, before Metal recycles it.
        blit.copy(from: drawable.texture, sourceSlice: 0, sourceLevel: 0, sourceOrigin: .init(),
                  sourceSize: size, to: readback, destinationOffset: 0,
                  destinationBytesPerRow: Fixture.stride, destinationBytesPerImage: pixels.count)
        blit.endEncoding()
        let shown = DispatchSemaphore(value: 0)
        drawable.addPresentedHandler { _ in shown.signal() }
        command.present(drawable)
        command.commit()
        command.waitUntilCompleted()
        guard command.status == .completed else { throw PresentationError.gpuFailure }
        guard shown.wait(timeout: .now() + 2) == .success,
              window.occlusionState.contains(.visible) else { throw PresentationError.notPresented }
        guard drawable.presentedTime > 0 else { return nil }
        return try Fixture.decode(readback, time: drawable.presentedTime)
    }
}

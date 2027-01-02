import AppKit
import CoreMedia
import DeliveryLevels

@MainActor
enum Exposure {
    case notObserved
    case invoked(Receipt)

    // A real, drawn entry point on the pilot desktop. No activation or inferred click.
    private final class ResumeButton: NSButton {
        private(set) var drawn = false
        private(set) var clicks = 0
        private(set) var receipt: Receipt?
        var resume: (() -> Receipt)?

        override func draw(_ dirtyRect: NSRect) {
            super.draw(dirtyRect)
            drawn = true
        }

        @objc func play() {
            clicks += 1
            guard clicks == 1, let resume else { return }
            self.resume = nil
            receipt = resume()
        }
    }

    static func invoke(onExposure: () -> Void, resume: @escaping () -> Receipt) throws -> Exposure {
        guard let screen = NSScreen.main else { return .notObserved }
        let visible = screen.visibleFrame
        let rect = NSRect(x: visible.minX + 12, y: visible.minY + 12, width: 160, height: 48)
        let panel = NSPanel(contentRect: rect, styleMask: [.borderless, .nonactivatingPanel],
                            backing: .buffered, defer: false)
        panel.hidesOnDeactivate = false
        panel.level = .floating
        panel.hasShadow = false
        panel.ignoresMouseEvents = true
        let button = ResumeButton(title: "Resume video", target: nil, action: nil)
        button.target = button
        button.action = #selector(ResumeButton.play)
        button.frame = NSRect(x: 10, y: 7, width: 140, height: 34)
        guard let content = panel.contentView else { throw DeliveryError("Missing resume panel content") }
        content.addSubview(button)
        panel.orderFrontRegardless()
        defer { panel.orderOut(nil) }
        panel.display()
        CATransaction.flush()
        let deadline = Date(timeIntervalSinceNow: 1)
        while !panel.occlusionState.contains(.visible), deadline.timeIntervalSinceNow > 0,
              let event = NSApp.nextEvent(matching: .any, until: deadline, inMode: .default, dequeue: true) {
            NSApp.sendEvent(event)
        }
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.1))
        guard button.window === panel, button.target === button, button.action == #selector(ResumeButton.play),
              button.clicks == 0 else { throw DeliveryError("Unexpected pilot control binding or click") }
        guard button.drawn, !button.isHiddenOrHasHiddenAncestor,
              panel.isVisible, panel.occlusionState.contains(.visible),
              visible.contains(panel.frame), button.visibleRect.contains(button.bounds) else {
            return .notObserved
        }
        onExposure()
        button.resume = resume
        button.performClick(nil)
        guard button.clicks == 1, let receipt = button.receipt else {
            throw DeliveryError("Expected one programmatic resume click")
        }
        return .invoked(receipt)
    }
}

/// One media clock per operation. The renderer samples its playhead to select
/// a frame from the 10 fps fixture. B seeks on this same clock after frame one.
@MainActor
final class Engine {
    private var clock: CMTimebase?

    func present(media: String, startMS: Int, observe: (DeliveryLevels.Observation.Kind) -> Void) throws -> PresentedFrame {
        let start = CMTime(value: Int64(startMS), timescale: 1_000)
        if clock == nil {
            guard CMTimebaseCreateWithSourceClock(allocator: kCFAllocatorDefault,
                                                    sourceClock: CMClockGetHostTimeClock(),
                                                    timebaseOut: &clock) == noErr,
                  let clock, CMTimebaseSetTime(clock, time: start) == noErr,
                  CMTimebaseSetRate(clock, rate: 1) == noErr else {
                observe(.engineFailed)
                throw DeliveryError("Could not start media clock")
            }
        } else if let clock, CMTimebaseSetTime(clock, time: start) != noErr {
            throw DeliveryError("Could not seek media clock")
        }
        guard let clock else { throw DeliveryError("Missing media clock") }
        let time = try advancingTime(clock, after: start)
        observe(.enginePlaying)
        let tick = CMTimeConvertScale(time, timescale: 10, method: .roundTowardZero).value
        return try Presentation.shared.present(media: media, startMS: Int(tick) * 100)
    }

    // A first read can land on the seek tick. A missing read or a timeout
    // leaves the effect unobserved, distinct from a rejected clock start.
    private func advancingTime(_ clock: CMTimebase, after start: CMTime) throws -> CMTime {
        let deadline = ContinuousClock.now.advanced(by: .milliseconds(20))
        repeat {
            var time = CMTime.invalid
            var rate = 0.0
            guard CMTimebaseGetTimeAndRate(clock, timeOut: &time, rateOut: &rate) == noErr,
                  time.isNumeric else { throw DeliveryError("Unreadable media clock") }
            if rate == 1, time > start { return time }
            Thread.sleep(forTimeInterval: 0.001)
        } while ContinuousClock.now < deadline
        throw DeliveryError("No observed media clock progress")
    }
}

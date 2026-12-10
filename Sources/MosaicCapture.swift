import Accelerate
import CoreGraphics
import CoreMedia
import CoreVideo
import Foundation
import ScreenCaptureKit

struct MosaicRegion: Equatable {
    let displayID: CGDirectDisplayID
    let overlayWindowID: CGWindowID
    let source: CGRect

    init?(displayID: CGDirectDisplayID, displayFrame: CGRect, overlayWindowID: CGWindowID, overlayFrame: CGRect) {
        let intersection = overlayFrame.intersection(displayFrame)
        guard !intersection.isEmpty, !intersection.isNull else { return nil }
        self.displayID = displayID
        self.overlayWindowID = overlayWindowID
        source = CGRect(x: intersection.minX - displayFrame.minX,
                        y: displayFrame.maxY - intersection.maxY,
                        width: intersection.width, height: intersection.height)
    }

    func usesSameCaptureSource(as other: MosaicRegion) -> Bool {
        displayID == other.displayID && overlayWindowID == other.overlayWindowID
    }

    var columns: Int { max(1, Int((source.width / 18).rounded(.up))) }
    var rows: Int { max(1, Int((source.height / 18).rounded(.up))) }

    func configuration() -> SCStreamConfiguration {
        let config = SCStreamConfiguration()
        let scale = min(1, 960 / max(source.width, source.height))
        config.sourceRect = source
        config.width = max(2, Int((source.width * scale).rounded()))
        config.height = max(2, Int((source.height * scale).rounded()))
        config.scalesToFit = true
        if #available(macOS 14, *) { config.preservesAspectRatio = false }
        config.minimumFrameInterval = CMTime(value: 1, timescale: 15)
        config.queueDepth = 3
        config.pixelFormat = kCVPixelFormatType_32BGRA
        config.showsCursor = false
        config.capturesAudio = false
        return config
    }
}

enum MosaicRaster {
    static func image(from pixelBuffer: CVPixelBuffer, columns: Int, rows: Int) -> CGImage? {
        guard CVPixelBufferGetPixelFormatType(pixelBuffer) == kCVPixelFormatType_32BGRA,
              CVPixelBufferLockBaseAddress(pixelBuffer, .readOnly) == kCVReturnSuccess else { return nil }
        defer { CVPixelBufferUnlockBaseAddress(pixelBuffer, .readOnly) }
        guard let base = CVPixelBufferGetBaseAddress(pixelBuffer) else { return nil }

        var input = vImage_Buffer(data: base, height: vImagePixelCount(CVPixelBufferGetHeight(pixelBuffer)),
                                  width: vImagePixelCount(CVPixelBufferGetWidth(pixelBuffer)),
                                  rowBytes: CVPixelBufferGetBytesPerRow(pixelBuffer))
        let bytesPerRow = columns * 4
        var pixels = Data(count: bytesPerRow * rows)
        let result = pixels.withUnsafeMutableBytes { bytes -> vImage_Error in
            var output = vImage_Buffer(data: bytes.baseAddress, height: vImagePixelCount(rows),
                                       width: vImagePixelCount(columns), rowBytes: bytesPerRow)
            // The scaler treats all four channels alike, so the buffer can stay in BGRA order.
            return vImageScale_ARGB8888(&input, &output, nil, vImage_Flags(kvImageHighQualityResampling))
        }
        guard result == kvImageNoError, let provider = CGDataProvider(data: pixels as CFData) else { return nil }
        let bitmap = CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipFirst.rawValue).union(.byteOrder32Little)
        return CGImage(width: columns, height: rows, bitsPerComponent: 8, bitsPerPixel: 32,
                       bytesPerRow: bytesPerRow, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                       bitmapInfo: bitmap, provider: provider, decode: nil,
                       shouldInterpolate: false, intent: .defaultIntent)
    }
}

@MainActor
final class MosaicCapture {
    private struct Session {
        let stream: SCStream
        let output: MosaicStreamOutput
        var region: MosaicRegion
        var hasFrame = false
    }

    static let pauseDuration: UInt64 = 3_000_000_000

    private(set) var requested: MosaicRegion?
    private var pausedRegion: MosaicRegion?
    private var pausedImage: CGImage?
    private var delayedStop: Task<Void, Never>?
    private var firstFrameTimeout: Task<Void, Never>?
    private var session: Session?
    private var changingStream = false
    private var dragging = false
    private var revision = 0
    private let outputQueue = DispatchQueue(label: "local.subtitlemask.mosaic", qos: .userInitiated)
    var onImage: ((CGImage?) -> Void)?
    var onAwaitingFirstFrame: ((Bool) -> Void)?
    var onFailure: ((String?) -> Void)?

    func show(_ region: MosaicRegion?, dragging: Bool = false) {
        let released = self.dragging && !dragging
        self.dragging = dragging
        let previousPause = pausedRegion
        let latestPausedImage = pausedImage
        pausedRegion = nil
        pausedImage = nil
        delayedStop?.cancel()
        delayedStop = nil

        if let region {
            let differentRegion = previousPause.map { $0 != region } ?? false
            if requested == nil || differentRegion || (previousPause != nil && session?.hasFrame != true) {
                waitForFirstFrame()
            }
            if differentRegion {
                onImage?(nil)
            } else if let latestPausedImage {
                onImage?(latestPausedImage)
            }
        } else {
            finishWaitingForFrame()
            if requested != nil || previousPause != nil { onImage?(nil) }
        }

        guard region != requested else {
            if released || previousPause != nil { retry() }
            return
        }
        setRequested(region)
    }

    func pause() {
        guard pausedRegion == nil, let requested else { return }
        pausedRegion = requested
        dragging = false
        finishWaitingForFrame()
        delayedStop = Task { [weak self] in
            do {
                try await Task.sleep(nanoseconds: Self.pauseDuration)
            } catch {
                return
            }
            guard let self else { return }
            self.delayedStop = nil
            self.setRequested(nil)
        }
    }

    private func setRequested(_ region: MosaicRegion?) {
        requested = region
        revision += 1
        onFailure?(nil)
        reconcile()
    }

    private func waitForFirstFrame() {
        finishWaitingForFrame()
        onAwaitingFirstFrame?(true)
        firstFrameTimeout = Task { [weak self] in
            do {
                try await Task.sleep(nanoseconds: 1_500_000_000)
            } catch {
                return
            }
            self?.finishWaitingForFrame()
        }
    }

    private func finishWaitingForFrame() {
        guard let firstFrameTimeout else { return }
        firstFrameTimeout.cancel()
        self.firstFrameTimeout = nil
        onAwaitingFirstFrame?(false)
    }

    func retry() {
        guard requested != nil, pausedRegion == nil, session == nil, !changingStream else { return }
        if firstFrameTimeout == nil { waitForFirstFrame() }
        revision += 1
        onFailure?(nil)
        reconcile()
    }

    private func reconcile() {
        guard !changingStream else { return }
        changingStream = true
        Task { await updateStream() }
    }

    private func updateStream() async {
        while true {
            let attempt = revision
            do {
                if let region = requested {
                    if pausedRegion == nil { try await apply(region) }
                } else {
                    await stop()
                }
            } catch {
                if attempt == revision && pausedRegion == nil {
                    finishWaitingForFrame()
                    if !dragging { onImage?(nil) }
                    onFailure?("暂时无法读取遮挡区域，重新显示遮挡可重试。")
                }
            }
            if dragging && session != nil && requested != nil {
                // Coalesce pointer events and leave time for a frame from the last crop.
                try? await Task.sleep(nanoseconds: 66_000_000)
            }
            if attempt == revision { break }
        }
        changingStream = false
    }

    private func apply(_ region: MosaicRegion) async throws {
        if let active = session, active.region.usesSameCaptureSource(as: region) {
            guard active.region != region else { return }
            do {
                try await active.stream.updateConfiguration(region.configuration())
                if session?.stream === active.stream {
                    session?.region = region
                    active.output.updateRegion(region)
                    return
                }
            } catch {
                // Reopen the current source if WindowServer rejects an in-place update.
            }
        }
        await stop()
        guard let latest = requested else { return }
        try await start(latest)
    }

    private func stop() async {
        guard let old = session else { return }
        session = nil
        try? await old.stream.stopCapture()
    }

    private func start(_ initialRegion: MosaicRegion) async throws {
        guard pausedRegion == nil else { return }
        let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
        guard pausedRegion == nil, let region = requested,
              initialRegion.usesSameCaptureSource(as: region) else { return }
        guard let display = content.displays.first(where: { $0.displayID == region.displayID }) else {
            throw CaptureError.displayUnavailable
        }

        let pid = ProcessInfo.processInfo.processIdentifier
        let ownApps = content.applications.filter { $0.processID == pid }
        let filter: SCContentFilter
        if !ownApps.isEmpty {
            filter = SCContentFilter(display: display, excludingApplications: ownApps, exceptingWindows: [])
        } else {
            let ownWindows = content.windows.filter {
                $0.windowID == region.overlayWindowID || $0.owningApplication?.processID == pid
            }
            guard ownWindows.contains(where: { $0.windowID == region.overlayWindowID }) else {
                throw CaptureError.overlayUnavailable
            }
            filter = SCContentFilter(display: display, excludingWindows: ownWindows)
        }

        let output = MosaicStreamOutput(region: region, image: { [weak self] stream, image in
            guard let self, self.requested != nil, let active = self.session,
                  active.stream === stream else { return }
            if let image {
                self.session?.hasFrame = true
                if let paused = self.pausedRegion {
                    if paused == active.region { self.pausedImage = image }
                } else {
                    self.onImage?(image)
                    self.finishWaitingForFrame()
                }
            } else if self.pausedRegion == nil && active.hasFrame && self.firstFrameTimeout == nil
                && !self.dragging && !self.changingStream {
                self.session?.hasFrame = false
                self.onImage?(nil)
            }
        }, stopped: { [weak self] stream in
            guard let self, self.session?.stream === stream else { return }
            self.session = nil
            if self.requested != nil && self.pausedRegion == nil && !self.changingStream {
                self.finishWaitingForFrame()
                if !self.dragging { self.onImage?(nil) }
                self.onFailure?("马赛克已中断，重新显示遮挡可重试。")
            }
        })
        let stream = SCStream(filter: filter, configuration: region.configuration(), delegate: output)
        try stream.addStreamOutput(output, type: .screen, sampleHandlerQueue: outputQueue)
        session = Session(stream: stream, output: output, region: region)
        do {
            try await stream.startCapture()
            guard session?.stream === stream else { throw CaptureError.streamInterrupted }
        } catch {
            if session?.stream === stream { session = nil }
            throw error
        }
    }

    private enum CaptureError: Error {
        case displayUnavailable
        case overlayUnavailable
        case streamInterrupted
    }
}

private final class MosaicStreamOutput: NSObject, SCStreamOutput, SCStreamDelegate {
    private let regionLock = NSLock()
    private var region: MosaicRegion
    let image: @MainActor (SCStream, CGImage?) -> Void
    let stopped: @MainActor (SCStream) -> Void

    init(region: MosaicRegion, image: @escaping @MainActor (SCStream, CGImage?) -> Void,
         stopped: @escaping @MainActor (SCStream) -> Void) {
        self.region = region
        self.image = image
        self.stopped = stopped
    }

    func updateRegion(_ region: MosaicRegion) {
        regionLock.withLock { self.region = region }
    }

    func stream(_ stream: SCStream, didOutputSampleBuffer sampleBuffer: CMSampleBuffer, of type: SCStreamOutputType) {
        guard type == .screen, sampleBuffer.isValid,
              let attachments = CMSampleBufferGetSampleAttachmentsArray(sampleBuffer, createIfNecessary: false)
                  as? [[SCStreamFrameInfo: Any]],
              let rawStatus = attachments.first?[.status] as? Int,
              let status = SCFrameStatus(rawValue: rawStatus) else { return }
        switch status {
        case .complete:
            guard let pixels = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
            let crop = regionLock.withLock { region }
            let frame = MosaicRaster.image(from: pixels, columns: crop.columns, rows: crop.rows)
            DispatchQueue.main.async { self.image(stream, frame) }
        case .blank, .suspended, .stopped:
            DispatchQueue.main.async { self.image(stream, nil) }
        default:
            break
        }
    }

    func stream(_ stream: SCStream, didStopWithError error: Error) {
        DispatchQueue.main.async { self.stopped(stream) }
    }
}

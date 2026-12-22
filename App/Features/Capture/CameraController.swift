@preconcurrency import AVFoundation
import Observation
import UIKit
import Vision

/// Live camera: finds covers and barcodes, and takes the photos.
@MainActor @Observable
final class CameraController {
    enum Availability { case checking, ready, denied, missing }

    private(set) var availability = Availability.checking
    private(set) var coverState = SteadinessTracker.State.searching
    /// Cover found in the image, from 0 to 1 from the top left.
    private(set) var coverOutline: CGRect?
    private(set) var isTorchOn = false

    /// Called when a cover stays still. Each cover calls it only once.
    @ObservationIgnored var onSteadyCover: (() -> Void)?
    @ObservationIgnored var onBarcode: ((ISBN) -> Void)?
    @ObservationIgnored var looksForCovers = true {
        didSet { if !looksForCovers { (coverOutline, coverState) = (nil, .searching) } }
    }

    @ObservationIgnored let session = AVCaptureSession()
    @ObservationIgnored private let photoOutput = AVCapturePhotoOutput()
    @ObservationIgnored private let queue = DispatchQueue(label: "com.dodopok.folium.camera", qos: .userInitiated)
    @ObservationIgnored private var device: AVCaptureDevice?
    /// Knows how the phone is being held, even with the screen locked in portrait.
    @ObservationIgnored private var rotation: AVCaptureDevice.RotationCoordinator?
    @ObservationIgnored private var frames: FrameReceiver?
    @ObservationIgnored private var tracker = SteadinessTracker()
    @ObservationIgnored private var photoCapture: PhotoCapture?

    /// Proportion of the photo in portrait.
    static let frameAspectRatio: CGFloat = 3.0 / 4

    // MARK: - Session

    func start() async {
        guard availability != .ready else {
            queue.async { [session] in if !session.isRunning { session.startRunning() } }
            return
        }
        guard let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back) else {
            availability = .missing
            return
        }
        guard await AVCaptureDevice.requestAccess(for: .video) else {
            availability = .denied
            return
        }
        guard configure(device) else {
            availability = .missing
            return
        }
        self.device = device
        rotation = AVCaptureDevice.RotationCoordinator(device: device, previewLayer: nil)
        availability = .ready
        queue.async { [session] in session.startRunning() }
    }

    func stop() {
        setTorch(false)
        queue.async { [session] in if session.isRunning { session.stopRunning() } }
    }

    private func configure(_ device: AVCaptureDevice) -> Bool {
        guard let input = try? AVCaptureDeviceInput(device: device) else { return false }
        session.beginConfiguration()
        defer { session.commitConfiguration() }
        session.sessionPreset = .photo
        guard session.canAddInput(input), session.canAddOutput(photoOutput) else { return false }
        session.addInput(input)
        session.addOutput(photoOutput)

        let receiver = FrameReceiver { [weak self] frame in self?.received(frame) }
        let videoOutput = AVCaptureVideoDataOutput()
        videoOutput.alwaysDiscardsLateVideoFrames = true
        videoOutput.videoSettings = [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_420YpCbCr8BiPlanarFullRange
        ]
        videoOutput.setSampleBufferDelegate(receiver, queue: receiver.queue)
        if session.canAddOutput(videoOutput) { session.addOutput(videoOutput) }
        frames = receiver

        for connection in [photoOutput.connection(with: .video), videoOutput.connection(with: .video)] {
            if let connection, connection.isVideoRotationAngleSupported(90) { connection.videoRotationAngle = 90 }
        }
        if (try? device.lockForConfiguration()) != nil {
            if device.isFocusModeSupported(.continuousAutoFocus) { device.focusMode = .continuousAutoFocus }
            device.unlockForConfiguration()
        }
        return true
    }

    // MARK: - Live reading

    private func received(_ frame: FrameReceiver.Frame) {
        if let isbn = frame.isbn { onBarcode?(isbn) }
        guard looksForCovers else { return }
        let state = tracker.update(outline: frame.outline, signature: frame.signature, at: frame.time)
        if coverOutline != frame.outline { coverOutline = frame.outline }
        if coverState != state { coverState = state }
        guard state == .steady else { return }
        tracker.markCaptured()
        onSteadyCover?()
    }

    func markCoverAsCaptured() { tracker.markCaptured() }
    func acceptSameCoverAgain() { tracker.forgetCaptured() }

    // MARK: - Photo and torch

    func takePhoto() async -> UIImage? {
        guard availability == .ready, session.isRunning, photoCapture == nil else { return nil }
        defer { photoCapture = nil }
        keepPhotoUpright()
        return await withCheckedContinuation { continuation in
            let capture = PhotoCapture { continuation.resume(returning: $0) }
            photoCapture = capture
            photoOutput.capturePhoto(with: AVCapturePhotoSettings(), delegate: capture)
        }
    }

    /// A shelf is often photographed with the phone on its side. Without this the books come out lying down.
    /// Only the photo turns: the live image stays in portrait, like the screen.
    private func keepPhotoUpright() {
        guard let rotation, let connection = photoOutput.connection(with: .video) else { return }
        let angle = rotation.videoRotationAngleForHorizonLevelCapture
        if connection.isVideoRotationAngleSupported(angle) { connection.videoRotationAngle = angle }
    }

    var hasTorch: Bool { availability == .ready && device?.hasTorch == true }

    func toggleTorch() { setTorch(!isTorchOn) }

    private func setTorch(_ isOn: Bool) {
        guard let device, device.hasTorch, isOn != isTorchOn, (try? device.lockForConfiguration()) != nil else {
            return
        }
        device.torchMode = isOn ? .on : .off
        device.unlockForConfiguration()
        isTorchOn = isOn
    }
}

/// Receives one photo and disappears.
private final class PhotoCapture: NSObject, AVCapturePhotoCaptureDelegate {
    private let onFinish: (UIImage?) -> Void
    init(onFinish: @escaping (UIImage?) -> Void) { self.onFinish = onFinish }

    func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {
        let image = photo.fileDataRepresentation().flatMap(UIImage.init(data:))
        onFinish(image?.resized(longestSide: PhotoLimits.longestSide))
    }
}

/// Analyses a few frames per second, outside the main thread.
private final class FrameReceiver: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate {
    struct Frame {
        var time: TimeInterval
        var outline: CGRect?
        var signature: FrameSignature?
        var isbn: ISBN?
    }

    private static let interval: TimeInterval = 0.12

    let queue = DispatchQueue(label: "com.dodopok.folium.frames", qos: .userInitiated)
    private let onFrame: @MainActor (Frame) -> Void
    private var lastTime: TimeInterval = 0

    init(onFrame: @escaping @MainActor (Frame) -> Void) { self.onFrame = onFrame }

    func captureOutput(
        _ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection
    ) {
        let time = CMSampleBufferGetPresentationTimeStamp(sampleBuffer).seconds
        guard time - lastTime >= Self.interval, let buffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        lastTime = time

        let covers = VNDetectRectanglesRequest.forCovers()
        let barcodes = VNDetectBarcodesRequest()
        barcodes.symbologies = [.ean13]
        try? VNImageRequestHandler(cvPixelBuffer: buffer).perform([covers, barcodes])

        let box = covers.results?.first?.boundingBox
        let outline = box.map { CGRect(x: $0.minX, y: 1 - $0.maxY, width: $0.width, height: $0.height) }
        let frame = Frame(
            time: time, outline: outline, signature: outline.flatMap { FrameSignature(buffer, inside: $0) },
            isbn: barcodes.results?.lazy.compactMap { $0.payloadStringValue.flatMap(ISBN.init) }.first)
        DispatchQueue.main.async { [onFrame] in MainActor.assumeIsolated { onFrame(frame) } }
    }
}

import CoreGraphics
import CoreVideo
import Foundation

/// Tiny grey version of the cover, enough to tell if it is still the same one.
struct FrameSignature: Equatable {
    static let side = 12
    /// Brightness of each cell, from 0 to 1.
    var cells: [Float]

    /// Average difference, from 0 to 1.
    func distance(to other: FrameSignature) -> Float {
        guard cells.count == other.cells.count, !cells.isEmpty else { return 1 }
        return zip(cells, other.cells).reduce(0) { $0 + abs($1.0 - $1.1) } / Float(cells.count)
    }

    init(cells: [Float]) { self.cells = cells }

    /// Samples the brightness plane of a camera frame inside `outline`, given from 0 to 1 from the top left.
    init?(_ buffer: CVPixelBuffer, inside outline: CGRect) {
        CVPixelBufferLockBaseAddress(buffer, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(buffer, .readOnly) }
        guard let base = CVPixelBufferGetBaseAddressOfPlane(buffer, 0) else { return nil }
        let width = CVPixelBufferGetWidthOfPlane(buffer, 0), height = CVPixelBufferGetHeightOfPlane(buffer, 0)
        let bytesPerRow = CVPixelBufferGetBytesPerRowOfPlane(buffer, 0)
        let pixels = base.assumingMemoryBound(to: UInt8.self)
        cells = (0..<Self.side * Self.side).map { index in
            let column = (CGFloat(index % Self.side) + 0.5) / CGFloat(Self.side)
            let row = (CGFloat(index / Self.side) + 0.5) / CGFloat(Self.side)
            let x = min(width - 1, max(0, Int((outline.minX + column * outline.width) * CGFloat(width))))
            let y = min(height - 1, max(0, Int((outline.minY + row * outline.height) * CGFloat(height))))
            return Float(pixels[y * bytesPerRow + x]) / 255
        }
    }
}

/// Decides when a cover has been still long enough to be photographed, once per cover.
struct SteadinessTracker {
    enum State: Equatable { case searching, holding, steady, alreadyCaptured }

    private static let holdTime: TimeInterval = 0.65
    private static let allowedMovement: CGFloat = 0.025
    /// Changes in light and focus stay below this; another cover goes well above it.
    private static let sameCoverDistance: Float = 0.07

    private var outline: CGRect?
    private var signature: FrameSignature?
    private var stillSince: TimeInterval?
    private var capturedSignature: FrameSignature?

    mutating func update(outline newOutline: CGRect?, signature newSignature: FrameSignature?, at time: TimeInterval)
        -> State
    {
        guard let newOutline, let newSignature else {
            outline = nil
            signature = nil
            stillSince = nil
            return .searching
        }
        let isStill = outline.map { Self.movement(from: $0, to: newOutline) < Self.allowedMovement } ?? false
        let looksTheSame = signature.map { $0.distance(to: newSignature) < Self.sameCoverDistance } ?? false
        outline = newOutline
        signature = newSignature
        if !isStill || !looksTheSame || stillSince == nil { stillSince = time }
        if let capturedSignature, capturedSignature.distance(to: newSignature) < Self.sameCoverDistance {
            return .alreadyCaptured
        }
        guard let stillSince, time - stillSince >= Self.holdTime else { return .holding }
        return .steady
    }

    /// Avoids photographing the same cover twice in a row.
    mutating func markCaptured() {
        capturedSignature = signature
        stillSince = nil
    }

    /// Accepts the same cover again, after "photograph again" or "undo".
    mutating func forgetCaptured() { capturedSignature = nil }

    private static func movement(from old: CGRect, to new: CGRect) -> CGFloat {
        max(abs(old.minX - new.minX), abs(old.minY - new.minY), abs(old.maxX - new.maxX), abs(old.maxY - new.maxY))
    }
}

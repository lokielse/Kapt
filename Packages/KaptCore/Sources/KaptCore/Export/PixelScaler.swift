import CoreVideo
import VideoToolbox

/// Hardware scaling between pixel buffers (VTPixelTransferSession).
final class PixelScaler {
    private let session: VTPixelTransferSession

    init() throws {
        var session: VTPixelTransferSession?
        let status = VTPixelTransferSessionCreate(allocator: nil, pixelTransferSessionOut: &session)
        guard status == noErr, let session else { throw ExportError.writerFailed("VTPixelTransferSession error \(status)") }
        VTSessionSetProperty(session, key: kVTPixelTransferPropertyKey_ScalingMode, value: kVTScalingMode_Normal)
        self.session = session
    }

    deinit { VTPixelTransferSessionInvalidate(session) }

    func transfer(_ source: CVPixelBuffer, to destination: CVPixelBuffer) throws {
        let status = VTPixelTransferSessionTransferImage(session, from: source, to: destination)
        guard status == noErr else { throw ExportError.writerFailed("Scaling failed (\(status))") }
    }
}

enum ReaderSettings {
    /// 8-bit 4:2:0 video-range, BT.709: the decode format for both exporters.
    static var video: [String: Any] { [
        kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange,
        kCVPixelBufferIOSurfacePropertiesKey as String: [String: Any](),
    ] }

    static func pixelBufferAttributes(_ size: PixelSize) -> [String: Any] {
        [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange,
            kCVPixelBufferWidthKey as String: size.width,
            kCVPixelBufferHeightKey as String: size.height,
            kCVPixelBufferIOSurfacePropertiesKey as String: [String: Any](),
        ]
    }
}

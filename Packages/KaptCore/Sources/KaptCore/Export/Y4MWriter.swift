import CoreVideo
import Foundation

/// Serializes NV12 frames as YUV4MPEG2 (planar 4:2:0) for gifski's stdin.
public enum Y4MWriter {
    /// Video-range BT.709; gifski is told `--y4m-color-override bt709` separately.
    public static func header(size: PixelSize, fps: Int) -> Data {
        Data("YUV4MPEG2 W\(size.width) H\(size.height) F\(fps):1 Ip A1:1 C420jpeg XCOLORRANGE=LIMITED\n".utf8)
    }

    /// `FRAME\n` + Y plane + U plane + V plane, without row padding.
    public static func frame(from pixelBuffer: CVPixelBuffer) throws -> Data {
        guard CVPixelBufferGetPixelFormatType(pixelBuffer) == kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange else {
            throw ExportError.writerFailed("Expected NV12 video-range frames")
        }
        CVPixelBufferLockBaseAddress(pixelBuffer, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(pixelBuffer, .readOnly) }

        let width = CVPixelBufferGetWidth(pixelBuffer)
        let height = CVPixelBufferGetHeight(pixelBuffer)
        let chromaWidth = width / 2, chromaHeight = height / 2
        let marker = Data("FRAME\n".utf8)
        var data = Data(count: marker.count + width * height + 2 * chromaWidth * chromaHeight)

        data.withUnsafeMutableBytes { (out: UnsafeMutableRawBufferPointer) in
            let dst = out.bindMemory(to: UInt8.self).baseAddress!
            marker.copyBytes(to: dst, count: marker.count)
            var offset = marker.count

            let yBase = CVPixelBufferGetBaseAddressOfPlane(pixelBuffer, 0)!.assumingMemoryBound(to: UInt8.self)
            let yStride = CVPixelBufferGetBytesPerRowOfPlane(pixelBuffer, 0)
            for row in 0..<height {
                (dst + offset).update(from: yBase + row * yStride, count: width)
                offset += width
            }

            let cBase = CVPixelBufferGetBaseAddressOfPlane(pixelBuffer, 1)!.assumingMemoryBound(to: UInt8.self)
            let cStride = CVPixelBufferGetBytesPerRowOfPlane(pixelBuffer, 1)
            let u = dst + offset
            let v = u + chromaWidth * chromaHeight
            for row in 0..<chromaHeight {
                let src = cBase + row * cStride
                for col in 0..<chromaWidth {
                    u[row * chromaWidth + col] = src[2 * col]
                    v[row * chromaWidth + col] = src[2 * col + 1]
                }
            }
        }
        return data
    }
}

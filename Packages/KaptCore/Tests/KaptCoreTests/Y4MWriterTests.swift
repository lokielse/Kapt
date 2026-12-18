import CoreVideo
import Foundation
import Testing
@testable import KaptCore

/// Builds an NV12 (420v) buffer from plane contents given without padding.
private func nv12(width: Int, height: Int, y: [UInt8], cbcr: [UInt8]) -> CVPixelBuffer {
    var buffer: CVPixelBuffer?
    CVPixelBufferCreate(nil, width, height, kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange, nil, &buffer)
    let pb = buffer!
    CVPixelBufferLockBaseAddress(pb, [])
    for (plane, bytes, rowLength, rows) in [(0, y, width, height), (1, cbcr, width, height / 2)] {
        let base = CVPixelBufferGetBaseAddressOfPlane(pb, plane)!.assumingMemoryBound(to: UInt8.self)
        let stride = CVPixelBufferGetBytesPerRowOfPlane(pb, plane)
        for row in 0..<rows {
            for col in 0..<rowLength { base[row * stride + col] = bytes[row * rowLength + col] }
        }
    }
    CVPixelBufferUnlockBaseAddress(pb, [])
    return pb
}

@Test func headerFormat() {
    #expect(String(decoding: Y4MWriter.header(size: PixelSize(width: 640, height: 400), fps: 15), as: UTF8.self)
        == "YUV4MPEG2 W640 H400 F15:1 Ip A1:1 C420jpeg XCOLORRANGE=LIMITED\n")
}

@Test func frameLayout() throws {
    let buffer = nv12(width: 4, height: 2, y: [16, 17, 18, 19, 20, 21, 22, 23], cbcr: [100, 200, 102, 202])
    let data = try Y4MWriter.frame(from: buffer)
    #expect(data == Data("FRAME\n".utf8) + Data([16, 17, 18, 19, 20, 21, 22, 23]) + Data([100, 102]) + Data([200, 202]))
}

@Test func frameStripsRowPadding() throws {
    let buffer = nv12(width: 6, height: 2, y: Array(0..<12).map(UInt8.init), cbcr: [1, 2, 3, 4, 5, 6])
    #expect(CVPixelBufferGetBytesPerRowOfPlane(buffer, 0) > 6)
    let data = try Y4MWriter.frame(from: buffer)
    #expect(data.count == 6 + 12 + 3 + 3)
    #expect(data[6..<18] == Data(Array(0..<12).map(UInt8.init)))
    #expect(data[18...] == Data([1, 3, 5, 2, 4, 6]))
}

@Test func frameRejectsNonNV12() throws {
    var buffer: CVPixelBuffer?
    CVPixelBufferCreate(nil, 4, 2, kCVPixelFormatType_32BGRA, nil, &buffer)
    #expect(throws: ExportError.self) { try Y4MWriter.frame(from: buffer!) }
}

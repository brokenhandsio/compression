import AsyncStreaming
import CompressionCore
import ContainersPreview
import Testing

@available(macOS 27.0, iOS 27.0, watchOS 27.0, tvOS 27.0, visionOS 27.0, *)
struct SinkWriter: CallerAsyncWriter, ~Copyable {
    typealias WriteElement = UInt8
    typealias WriteFailure = any Error

    final class Received {
        var bytes: [UInt8] = []
        var finishes = 0
    }

    var buffer: Received

    mutating func write<Buffer>(
        buffer: inout Buffer
    ) async throws(any Error)
    where Buffer: ContainersPreview.RangeReplaceableContainer, UInt8 == Buffer.Element, Buffer: ~Copyable, Buffer.Element: ~Copyable {
        for byte in buffer {
            self.buffer.bytes.append(byte)
        }
    }

    consuming func finish<Buffer>(
        buffer: inout Buffer, finalElement: consuming ()
    ) async throws(any Error)
    where Buffer: ContainersPreview.RangeReplaceableContainer, UInt8 == Buffer.Element, Buffer: ~Copyable, Buffer.Element: ~Copyable {
        for byte in buffer {
            self.buffer.bytes.append(byte)
        }
    }
}

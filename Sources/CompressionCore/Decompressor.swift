/// An incremental decompressor. Accepts compressed input in arbitrarily-sized chunks.
///
/// No `finish` step: the underlying format signals end-of-stream itself.
public protocol Decompressor: ~Copyable, Sendable {
    associatedtype Configuration: DecompressorConfiguration
    associatedtype CodecError: Error & Equatable & Sendable = Never

    var configuration: Configuration { get }

    /// True once the format's end-of-stream marker has been observed.
    ///
    /// Compression formats are self-terminating, so this is the only way to
    /// distinguish a completely decompressed stream from one whose input was
    /// truncated. Consumers should check this after the last chunk has been
    /// fed and treat `false` as an error.
    var isFinished: Bool { get }

    init(configuration: Configuration)

    /// Decompress `chunk` into the provided `OutputSpan`.
    @discardableResult
    mutating func decompress(
        _ chunk: Span<UInt8>,
        into output: inout OutputSpan<UInt8>
    ) throws(DecompressionError<CodecError>) -> StreamStep

    /// Discard all stream state and start over, keeping `configuration`.
    ///
    /// Any data compressed after this is independent of what came before, so it
    /// decodes on its own. A stream that was never finished is dropped.
    mutating func reset()
}

extension Decompressor where Self: ~Copyable {
    public consuming func decompressAll(
        _ data: Span<UInt8>,
        into output: inout OutputSpan<UInt8>
    ) throws(DecompressionError<CodecError>) {
        let result = try self.decompress(data, into: &output)

        switch result.status {
        case .finished: return
        case .outputIsFull: throw .init(.outputBufferTooSmall)
        case .awaitingInput: throw .init(.truncatedInput)
        }
    }

    // public consuming func decompressAll(_ data: Span<UInt8>) throws(DecompressionError<CodecError>) {
    //     var output = [UInt8]()
    //     output.reserveCapacity(initialCapacity(for: input))
    //     try decompress(data, appendingTo: &output)
    //     guard isFinished else { throw CompressionError(.truncatedInput) }
    //     return output
    // }
}

extension Decompressor where Self: ~Copyable {
    /// Decompress `chunk`, calling a throwing `handler` with each piece of output.
    ///
    /// - Returns: how many bytes of `chunk` were consumed
    @discardableResult
    public mutating func decompress(
        _ chunk: Span<UInt8>,
        handler: (Span<UInt8>) throws -> Void
    ) throws -> Int {
        var consumed = 0
        var status: StreamStep.Status = .awaitingInput
        try withTemporaryAllocation(of: UInt8.self, capacity: defaultOutputBufferSize) { output throws in
            repeat {
                let result = try decompress(chunk.extracting(consumed...), into: &output)
                consumed += result.consumed
                status = result.status
                if !output.isEmpty {
                    try handler(output.span)
                    output.removeAll()
                }
            } while status == .outputIsFull
        }
        return consumed
    }

    /// Decompress `chunk` and append the output to `output`.
    ///
    /// If this throws, `output` may hold up to one `defaultOutputBufferSize` of bytes
    /// past `maxDecompressedSize`, so discard it.
    ///
    /// - Returns: how many bytes of `chunk` were consumed
    @discardableResult
    package mutating func decompress(
        _ chunk: Span<UInt8>,
        appendingTo output: inout [UInt8]
    ) throws(DecompressionError<CodecError>) -> Int {
        var consumed = 0
        var status: StreamStep.Status = .awaitingInput
        repeat {
            let spare = min(output.capacity - output.count, defaultOutputBufferSize)
            try output.append(addingCapacity: spare > 0 ? spare : defaultOutputBufferSize) { tail throws(DecompressionError<CodecError>) in
                let result = try decompress(chunk.extracting(consumed...), into: &tail)
                consumed += result.consumed
                status = result.status
            }
        } while status == .outputIsFull
        return consumed
    }
}

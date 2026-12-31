/// An incremental compressor. Carries LZ77 (or equivalent) context across calls.
///
/// Feed bytes with `compress(_:handler:)` until done, then call `finish(handler:)`
/// to flush the final block.
public protocol Compressor: ~Copyable, Sendable {
    associatedtype Configuration: CompressorConfiguration
    associatedtype Failure: Swift.Error = Never

    var configuration: Configuration { get }

    init(configuration: Configuration)

    /// Compress `chunk` into the provided `OutputSpan`.
    @discardableResult
    mutating func compress(
        _ chunk: Span<UInt8>,
        into output: inout OutputSpan<UInt8>
    ) throws(Failure) -> StreamStep

    /// Flush any remaining compressed data and finalize the stream.
    ///
    /// - Returns: `.finished` once the stream is complete, or `.outputIsFull`
    ///   if `output` ran out of room: drain it and call again.
    @discardableResult
    mutating func finish(
        into output: inout OutputSpan<UInt8>
    ) throws(Failure) -> StreamStep.Status
}

extension Compressor where Self: ~Copyable {
    /// Returns the size of the buffer you should allocate if using the ``compress(_:into:)`` API.
    func upperBound(forInputSize inputSize: Int) -> Int {
        0
    }

    public consuming func compressAll(_ input: Span<UInt8>) throws(Failure) -> [UInt8] {
        var consumed: Int = 0
        var status: StreamStep.Status = .awaitingInput

        let capacity = self.upperBound(forInputSize: input.count)
        return try [UInt8](capacity: capacity) { outputSpan throws(Failure) in
            repeat {
                let result = try self.compress(input.extracting(consumed...), into: &outputSpan)
                status = result.status
                consumed += result.consumed
            } while status != .awaitingInput

            try self.finish(into: &outputSpan)
        }
    }

    public consuming func compressAll(_ input: [UInt8]) throws(Failure) -> [UInt8] {
        try self.compressAll(input.span)
    }
}

extension Compressor where Self: ~Copyable {
    /// Compress `chunk` and call `handler` with the compressed result.
    ///
    /// If the `handler` throws, the stream can't continue.
    /// Call `reset()` before using it again.
    public mutating func compress(
        _ chunk: Span<UInt8>,
        handler: (Span<UInt8>) throws -> Void
    ) throws {
        var consumed = 0
        var status: StreamStep.Status = .outputIsFull
        try withTemporaryAllocation(of: UInt8.self, capacity: defaultOutputBufferSize) { output in
            repeat {
                let result = try compress(chunk.extracting(consumed...), into: &output)
                consumed += result.consumed
                status = result.status
                if !output.isEmpty {
                    try handler(output.span)
                    output.removeAll()
                }
            } while status == .outputIsFull
        }
    }

    /// Flush any remaining compressed data and finalize the stream.
    ///
    /// If the `handler` throws, the stream can't continue.
    /// Call `reset()` before using it again.
    public mutating func finish(
        handler: (Span<UInt8>) throws -> Void
    ) throws {
        var isFinished: StreamStep.Status = .awaitingInput
        try withTemporaryAllocation(of: UInt8.self, capacity: defaultOutputBufferSize) { output in
            repeat {
                isFinished = try finish(into: &output)
                if !output.isEmpty {
                    try handler(output.span)
                    output.removeAll()
                }
            } while isFinished != .finished
        }
    }
}

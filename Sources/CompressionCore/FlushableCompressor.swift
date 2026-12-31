public protocol FlushableCompressor: Compressor, ~Copyable {
    /// Flush any remaining compressed data.
    ///
    /// - Returns: `.awaitingInput` once everything is written, or `.outputIsFull`
    ///   if `output` ran out of room: drain it and call again.
    @discardableResult
    mutating func flush(
        into output: inout OutputSpan<UInt8>
    ) throws(Failure) -> StreamStep.Status
}

extension FlushableCompressor where Self: ~Copyable {
    /// Emit all pending compressed data without ending the stream.
    ///
    /// If the `handler` throws, the stream can't continue.
    /// Call `reset()` before using it again.
    public mutating func flush(
        handler: (Span<UInt8>) throws -> Void
    ) throws {
        var isFlushed: StreamStep.Status = .outputIsFull
        try withTemporaryAllocation(of: UInt8.self, capacity: defaultOutputBufferSize) { output in
            repeat {
                isFlushed = try flush(into: &output)
                if !output.isEmpty {
                    try handler(output.span)
                    output.removeAll()
                }
            } while isFlushed == .outputIsFull
        }
    }
}

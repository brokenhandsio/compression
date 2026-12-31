import CZstd
public import CompressionCore

extension Zstd {
    public struct Compressor: FlushableCompressor, ~Copyable {
        public let configuration: CompressionConfiguration

        @usableFromInline
        let stream: ZstdStreamBox

        @usableFromInline
        var isFinished: Bool

        public init(configuration: CompressionConfiguration = .default) {
            self.configuration = configuration
            self.stream = .compression()

            unsafe preconditionCheck(ZSTD_CCtx_setParameter(stream.value, ZSTD_c_strategy, Int32(configuration.strategy.rawValue)))
            unsafe preconditionCheck(ZSTD_CCtx_setParameter(stream.value, ZSTD_c_compressionLevel, Int32(configuration.level.rawValue)))

            self.isFinished = false
        }

        deinit {
            unsafe ZSTD_freeCCtx(stream.value)
        }

        @inlinable
        public mutating func compress(_ chunk: Span<UInt8>, into output: inout OutputSpan<UInt8>) throws(Zstd.Error) -> StreamStep {
            precondition(!self.isFinished, "Stream is finished, call reset if you want to start over")

            var consumed = 0

            while consumed < chunk.count {
                guard !output.isFull else { return .init(consumed: consumed, status: .outputIsFull) }

                let result = unsafe output.withUnsafeMutableBufferPointer { tail, initialisedCount -> CZstd_StreamResult? in
                    let free = tail.count - initialisedCount
                    guard free > 0, let base = tail.baseAddress else { return nil }

                    let result = unsafe CZstd_compressStream2(
                        stream.value,
                        base.advanced(by: initialisedCount),
                        free,
                        chunk.extracting(consumed...),
                        ZSTD_e_continue
                    )

                    initialisedCount += result.produced
                    return result
                }
                // Nowhere to write: the caller has to drain before we can go on.
                guard let result else { return .init(consumed: consumed, status: .outputIsFull) }

                try Zstd.check(result.status)
                consumed += result.consumed
            }

            return .init(consumed: consumed, status: .awaitingInput)
        }

        @inlinable
        public mutating func finish(into output: inout OutputSpan<UInt8>) throws(Zstd.Error) -> StreamStep.Status {
            guard !isFinished else { return .finished }
            guard !output.isFull else { return .outputIsFull }

            let result = unsafe output.withUnsafeMutableBufferPointer { tail, initialisedCount -> CZstd_StreamResult? in
                let free = tail.count - initialisedCount
                guard free > 0, let base = tail.baseAddress else { return nil }

                let result = unsafe CZstd_compressStream2NoInput(
                    stream.value,
                    base.advanced(by: initialisedCount),
                    free,
                    ZSTD_e_end
                )
                initialisedCount += result.produced
                return result
            }
            // Nowhere to write: not finished, call again with room.
            guard let result else { return .outputIsFull }

            if try Zstd.check(result.status) == 0 {
                self.isFinished = true
            }

            return self.isFinished ? .finished : .outputIsFull
        }

        /// Discard all stream state and start over, keeping `configuration`.
        ///
        /// Any data compressed after this is independent of what came before, so it
        /// decodes on its own. A stream that was never finished is dropped.
        @inlinable
        public mutating func reset() {
            unsafe ZSTD_CCtx_reset(self.stream.value, ZSTD_reset_session_only)
            self.isFinished = false
        }

        @inlinable
        public mutating func flush(into output: inout OutputSpan<UInt8>) throws(Zstd.Error) -> StreamStep.Status {
            precondition(!isFinished, "Stream is finished, call reset if you want to start over")
            guard !output.isFull else { return .outputIsFull }

            let free = output.freeCapacity
            let result = unsafe output.withUnsafeMutableBufferPointer { tail, initialisedCount -> CZstd_StreamResult? in
                guard free > 0, let base = tail.baseAddress else { return nil }

                let result = unsafe CZstd_compressStream2NoInput(
                    stream.value,
                    base.advanced(by: initialisedCount),
                    free,
                    ZSTD_e_flush
                )
                initialisedCount += result.produced
                return result
            }
            // Nowhere to write: not flushed, call again with room.
            guard let result else { return .outputIsFull }

            // A flush is complete when the output was not completely filled.
            // Otherwise there would likely be something else to write
            let flushed = try Zstd.check(result.status) == 0 && result.produced < free
            return flushed ? .awaitingInput : .outputIsFull
        }
    }
}

extension Zstd {
    @inline(__always)
    @discardableResult
    static func preconditionCheck(_ result: Int) -> Int {
        guard ZSTD_isError(result) == 0 else {
            preconditionFailure("Zstd errored \(Zstd.Error(code: result))")
        }
        return result
    }
}

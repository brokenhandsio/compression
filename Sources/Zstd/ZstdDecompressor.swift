import CZstd
public import CompressionCore

extension Zstd {
    public struct Decompressor: CompressionCore.Decompressor, ~Copyable {
        public let configuration: DecompressionConfiguration

        @usableFromInline
        var stream: ZstdStreamBox

        @usableFromInline
        var decompressedBytesCount: Int

        @usableFromInline
        var hasStoredOutput: Bool

        @usableFromInline
        var _isFinished: Bool
        /// True once end-of-stream has been observed.
        /// Resets to `false` when a concatenated stream starts a new member.
        public internal(set) var isFinished: Bool {
            @inlinable
            get { _isFinished }
            @usableFromInline
            set { _isFinished = newValue }
        }

        public init(configuration: DecompressionConfiguration = .default) {
            self.configuration = configuration
            self.decompressedBytesCount = 0
            self._isFinished = false
            self.hasStoredOutput = false

            self.stream = .decompression()
            unsafe Zstd.preconditionCheck(ZSTD_DCtx_setParameter(stream.value, ZSTD_d_windowLogMax, configuration.effectiveWindowLogMax))
        }

        deinit {
            unsafe ZSTD_freeDCtx(stream.value)
        }

        @inlinable
        public mutating func decompress(
            _ chunk: Span<UInt8>, into output: inout OutputSpan<UInt8>
        ) throws(DecompressionError<Zstd.Error>) -> StreamStep {
            var consumed = 0

            while true {
                // Nowhere to write, return so we get a new buffer
                if output.isFull {
                    self.hasStoredOutput = true
                    return .init(consumed: consumed, status: .outputIsFull)
                }
                // Nothing to compress, request more data
                if chunk.extracting(consumed...).isEmpty && (!self.hasStoredOutput || self._isFinished) {
                    return .init(consumed: consumed, status: self._isFinished ? .finished : .awaitingInput)
                }
                self.hasStoredOutput = false

                // We got new bytes and a place to write them:
                // we're not done even if we were before, but check if the policy allows it
                if _isFinished {
                    switch self.configuration.trailingDataPolicy {
                    case .concatenate: self._isFinished = false
                    case .reject: throw .init(.unexpectedTrailingData)
                    case .stop: return .init(consumed: consumed, status: .finished)
                    }
                }

                let result = unsafe output.withUnsafeMutableBufferPointer { tail, initialisedCount -> CZstd_StreamResult? in
                    let free = tail.count - initialisedCount
                    guard free > 0, let base = tail.baseAddress else { return nil }

                    let result = unsafe CZstd_decompressStream(
                        self.stream.value,
                        base.advanced(by: initialisedCount),
                        free,
                        chunk.extracting(consumed...)
                    )

                    initialisedCount += result.produced
                    return result
                }
                // Nowhere to write: return so the caller can drain the buffer
                guard let result else {
                    self.hasStoredOutput = true
                    return .init(consumed: consumed, status: .outputIsFull)
                }

                do {
                    try Zstd.check(result.status)
                } catch {
                    throw .init(.codec, underlying: error)
                }
                consumed += result.consumed

                self.decompressedBytesCount += result.produced
                if let max = configuration.maxDecompressedSize, self.decompressedBytesCount > max {
                    throw .init(.maxDecompressedSizeExceeded)
                }

                // Zstd says we're done
                if result.status == 0 {
                    if consumed > chunk.count {
                        preconditionFailure("This should be impossible: we cannot have consumed more bytes than the input has")
                    }

                    // We're done with the current frame
                    if consumed == chunk.count {
                        self._isFinished = true
                        if let expectedContentSize = self.configuration.expectedContentSize,
                            self.decompressedBytesCount != expectedContentSize
                        {
                            // If we expect concatenation, we might not be done,
                            // and the `expectedContentSize` might refer to the total size and not the single frame's
                            if self.configuration.trailingDataPolicy == .concatenate, self.decompressedBytesCount < expectedContentSize {
                                self._isFinished = false
                            } else {
                                throw .init(.contentSizeMismatch(expected: expectedContentSize, actual: self.decompressedBytesCount))
                            }
                        }

                        return .init(consumed: consumed, status: .finished)
                    }

                    // Not quite done yet: there's more data in the input
                    switch configuration.trailingDataPolicy {
                    case .reject:
                        // If we don't allow for exstra trailing data, throw
                        self._isFinished = true
                        throw .init(.unexpectedTrailingData)

                    case .stop:
                        // If we want to stop after reaching a frame's end, return
                        self._isFinished = true

                        if let expectedContentSize = configuration.expectedContentSize {
                            guard decompressedBytesCount == expectedContentSize else {
                                throw .init(.contentSizeMismatch(expected: expectedContentSize, actual: decompressedBytesCount))
                            }
                        }

                        return .init(consumed: consumed, status: .finished)

                    case .concatenate:
                        // If we want to concatenate frames, continue
                        self._isFinished = false
                    }
                }

                // Room left and no frame end: zstd used all the input and wrote everything it had
                if consumed == chunk.count, !output.isFull {
                    return .init(consumed: consumed, status: .awaitingInput)
                }
            }
        }

        @inlinable
        public mutating func reset() {
            unsafe ZSTD_DCtx_reset(self.stream.value, ZSTD_reset_session_only)
            self.hasStoredOutput = false
            self._isFinished = false
            self.decompressedBytesCount = 0
        }
    }
}

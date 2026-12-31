@preconcurrency @unsafe import CZlib
import CompressionCore

extension Deflate {
    public struct Compressor: FlushableCompressor, ~Copyable {
        public let configuration: Deflate.CompressionConfiguration

        @usableFromInline
        let stream: ZStreamBox

        @usableFromInline
        var isFinished: Bool

        public init(configuration: Configuration = .default) {
            self.configuration = configuration
            self.stream = .init()
            self.isFinished = false
            unsafe stream.value.zalloc = nil
            unsafe stream.value.zfree = nil
            unsafe stream.value.opaque = nil

            let rt = unsafe CZlib_deflateInit2(
                &stream.value,
                Int32(configuration.level.rawValue),
                CZLIB_Z_DEFLATED,
                configuration.format.windowBits,
                Int32(configuration.memory.rawValue),
                configuration.strategy.rawValue,
            )
            precondition(rt == CZLIB_Z_OK, "deflateInit2 failed: \(rt)")
        }

        deinit {
            unsafe CZlib.czlib_z_deflateEnd(&stream.value)
        }

        @inlinable
        public mutating func compress(
            _ chunk: Span<UInt8>,
            into output: inout OutputSpan<UInt8>
        ) throws(CompressionError<Deflate.Error>) -> StreamStep {
            precondition(!self.isFinished, "Stream is finished, call reset if you want to start over")

            guard !output.isFull else { return .init(consumed: 0, status: .outputIsFull) }

            unsafe stream.value.avail_in = UInt32(chunk.count)
            unsafe stream.value.next_in = CZlib_voidPtr_to_BytefPtr(chunk)

            loop: repeat {
                let status = try deflateStep(flag: CZLIB_Z_NO_FLUSH, into: &output)

                switch status {
                case CZLIB_Z_OK, CZLIB_Z_BUF_ERROR:
                    if output.freeCapacity == 0 {
                        break loop
                    }
                default:
                    throw .init(.codec, underlying: .init(code: status))
                }
            } while unsafe (stream.value.avail_in > 0 || stream.value.avail_out == 0)

            let consumed = unsafe chunk.count - Int(stream.value.avail_in)
            return .init(consumed: consumed, status: consumed == chunk.count ? .awaitingInput : .outputIsFull)
        }

        /// Emit all pending compressed data, aligned to a byte boundary, without ending the stream.
        ///
        /// If this returns `.outputIsFull`, keep more than 6 bytes free to avoid
        /// emitting repeated flush markers.
        @inlinable
        @discardableResult
        public mutating func flush(
            into output: inout OutputSpan<UInt8>
        ) throws(CompressionError<Deflate.Error>) -> StreamStep.Status {
            guard output.freeCapacity > 0 else { return .outputIsFull }

            unsafe stream.value.avail_in = 0
            unsafe stream.value.next_in = nil
            try deflateStep(flag: CZLIB_Z_SYNC_FLUSH, into: &output)

            // zlib signals a complete flush by leaving output space unused.
            return unsafe stream.value.avail_out != 0 ? .awaitingInput : .outputIsFull
        }

        @inlinable
        public mutating func finish(
            into output: inout OutputSpan<UInt8>
        ) throws(CompressionError<Deflate.Error>) -> StreamStep.Status {
            guard !self.isFinished else { return .finished }
            unsafe stream.value.avail_in = 0
            guard !output.isFull else { return .outputIsFull }

            let status = try deflateStep(flag: CZLIB_Z_FINISH, into: &output)

            self.isFinished = status == CZLIB_Z_STREAM_END
            return self.isFinished ? .finished : .outputIsFull
        }

        /// Discard all stream state and start over, keeping `configuration`.
        ///
        /// Any data compressed after this is independent of what came before, so it
        /// decodes on its own. A stream that was never finished is dropped.
        @inlinable
        public mutating func reset() {
            unsafe czlib_z_deflateReset(&self.stream.value)
            self.isFinished = false
        }

        /// Run a single `deflate` call into the free space of `output`.
        ///
        /// `output` must have free capacity.
        @inlinable
        @discardableResult
        func deflateStep(
            flag: Int32,
            into output: inout OutputSpan<UInt8>
        ) throws(CompressionError<Deflate.Error>) -> Int32 {
            let free = output.freeCapacity
            precondition(free > 0, "Output buffer is full")

            let status = unsafe output.withUnsafeMutableBufferPointer { tail, initialisedCount -> Int32 in
                guard let base = tail.baseAddress else { return CZLIB_Z_BUF_ERROR }

                unsafe stream.value.avail_out = UInt32(free)
                unsafe stream.value.next_out = CZlib_voidPtr_to_BytefPtr_mut(base + initialisedCount, free)

                let status = unsafe CZlib.czlib_z_deflate(&stream.value, flag)
                initialisedCount += free - Int(unsafe stream.value.avail_out)
                return status
            }

            switch status {
            case CZLIB_Z_OK, CZLIB_Z_BUF_ERROR, CZLIB_Z_STREAM_END:
                return status
            case CZLIB_Z_MEM_ERROR:
                throw .init(.insufficientMemory)
            default:
                throw .init(.codec, underlying: .init(code: status))
            }
        }
    }
}

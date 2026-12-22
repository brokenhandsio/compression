import AsyncStreaming
import BasicContainers
import ContainersPreview

@available(macOS 27.0, iOS 27.0, watchOS 27.0, tvOS 27.0, visionOS 27.0, *)
public struct CallerCompressionWriter<
    Algorithm: StreamingCompressionAlgorithm,
    Downstream: CallerAsyncWriter & ~Copyable
>: CallerAsyncWriter, ~Copyable
where Downstream.WriteElement == UInt8 {
    public typealias Compressor = Algorithm.StreamingCompressor
    public typealias WriteElement = UInt8
    public typealias WriteFailure = EitherError<Compressor.Failure, Downstream.WriteFailure>
    public typealias FinalElement = Downstream.FinalElement

    let chunkSize: Int
    var compressor: Compressor
    var output: RigidArray<UInt8>
    var downstream: Downstream

    public init(
        configuration: Algorithm.CompressionConfiguration,
        chunkSize: Int = 64 * 1024,
        downstream: consuming Downstream
    ) {
        precondition(chunkSize > 0, "chunkSize must be positive")
        self.compressor = .init(configuration: configuration)
        self.chunkSize = chunkSize
        self.output = .init(capacity: chunkSize)
        self.downstream = downstream
    }

    /// Compresses the whole buffer and incrementally writes n chunks of `chunkSize` into the
    /// downstream writer.
    public mutating func write<Buffer>(
        buffer: inout Buffer
    ) async throws(EitherError<Compressor.Failure, Downstream.WriteFailure>)
    where
        Buffer: RangeReplaceableContainer<UInt8> & ~Copyable
    {
        var index = buffer.startIndex

        while index < buffer.endIndex {
            var result: StreamStep = .initial

            do {
                var next = index
                // `addingCount: output.freeCapacity` because the output is already initialised to
                // `chunkSize` and we won't be going over that
                try output.append(addingCount: self.output.freeCapacity) { outputSpan throws(Compressor.Failure) in
                    let chunk = buffer.nextSpan(after: &next, maxCount: chunkSize)
                    result = try compressor.compress(chunk, into: &outputSpan)
                }
            } catch {
                throw .first(error)
            }

            index = buffer.index(index, offsetBy: result.consumed)

            if result.status == .outputIsFull {
                do {
                    try await self.downstream.write(buffer: &output)
                } catch {
                    throw .second(error)
                }
                self.output.removeAll()
            }
        }
    }

    public consuming func finish<Buffer>(
        buffer: inout Buffer, finalElement: consuming FinalElement
    ) async throws(EitherError<Compressor.Failure, Downstream.WriteFailure>)
    where
        Buffer: RangeReplaceableContainer<UInt8> & ~Copyable
    {
        // Compress buffer first if not empty
        if !buffer.isEmpty {
            try await self.write(buffer: &buffer)
        }

        // Finish the compressor first and flush buffer into downstream if needed
        var status: StreamStep.Status = .awaitingInput
        loop: while true {
            do {
                // `addingCount: output.freeCapacity` because the output is already initialised to
                // `chunkSize` and we won't be going over that
                try self.output.append(addingCount: self.output.freeCapacity) { outputSpan throws(Compressor.Failure) in
                    status = try self.compressor.finish(into: &outputSpan)
                }
            } catch {
                throw .first(error)
            }

            switch status {
            case .awaitingInput: preconditionFailure("finish cannot return awaitingInput")
            case .outputIsFull:
                do {
                    try await self.downstream.write(buffer: &output)
                } catch {
                    throw .second(error)
                }
                self.output.removeAll()
            case .finished: break loop
            }
        }

        // Finish downstream when done
        do {
            try await self.downstream.finish(buffer: &output, finalElement: finalElement)
        } catch {
            throw .second(error)
        }
    }
}

#if canImport(_Concurrency)
import _Concurrency
extension AsyncSequence {
    @available(macOS 27.0, iOS 27.0, watchOS 27.0, tvOS 27.0, visionOS 27.0, *)
    public func compressed<Configuration: CompressionParameters, Writer: CallerAsyncWriter>(
        using configuration: Configuration,
        into writer: Writer
    ) -> CallerCompressionWriter<Configuration.Algorithm, Writer>
    where Configuration == Configuration.Algorithm.CompressionConfiguration {
        CallerCompressionWriter(configuration: configuration, downstream: writer)
    }
}
#endif

import AsyncStreaming
import BasicContainers
import ContainersPreview

@available(macOS 27.0, iOS 27.0, watchOS 27.0, tvOS 27.0, visionOS 27.0, *)
public struct DecompressionReader<
    Algorithm: StreamingDecompressionAlgorithm,
    Upstream: AsyncReader & ~Copyable
>: AsyncReader, ~Copyable where Upstream.ReadElement == UInt8 {
    public typealias Decompressor = Algorithm.StreamingDecompressor

    public typealias Buffer = UniqueArray<UInt8>
    public typealias ReadElement = UInt8
    public typealias ReadFailure = EitherError<Upstream.ReadFailure, Decompressor.Failure>
    public typealias FinalElement = Upstream.FinalElement

    private var buffer: Buffer
    var decompressor: Decompressor
    var upstream: Upstream

    public init(
        configuration: Algorithm.DecompressionConfiguration,
        upstream: consuming Upstream
    ) {
        self.buffer = .init()
        self.decompressor = .init(configuration: configuration)
        self.upstream = upstream
    }

    public mutating func read<Return, Failure>(
        body: nonisolated(nonsending) (inout UniqueArray<UInt8>, consuming Upstream.FinalElement?) async throws(Failure) -> Return
    ) async throws(EitherError<ReadFailure, Failure>) -> Return
    where Failure: Error, Return: ~Copyable {
        let finalElement: FinalElement?

        do {
            finalElement = try await upstream.read { upstreamBuffer, upstreamFinalElement throws(Decompressor.Failure) in
                var index = upstreamBuffer.startIndex

                while index < upstreamBuffer.endIndex {
                    var next = index
                    let chunk = upstreamBuffer.nextSpan(after: &next)

                    try buffer.append(addingCount: chunk.count) { outputSpan throws(Decompressor.Failure) in
                        let result = try decompressor.decompress(chunk, into: &outputSpan)
                        index = upstreamBuffer.index(index, offsetBy: result.consumed)
                    }

                    if decompressor.isFinished, decompressor.configuration.trailingDataPolicy == .stop { break }
                }

                return upstreamFinalElement
            }
        } catch {
            throw .first(error)
        }

        do {
            return try await body(&self.buffer, finalElement)
        } catch {
            throw .second(error)
        }
    }
}

#if canImport(_Concurrency)
import _Concurrency
extension AsyncSequence {
    @available(macOS 27.0, iOS 27.0, watchOS 27.0, tvOS 27.0, visionOS 27.0, *)
    public func decompressed<Configuration: CompressionParameters>(
        configuration: Configuration,
    ) -> DecompressionReader<Configuration.Algorithm, AsyncSequenceReader<Self>>
    where Configuration == Configuration.Algorithm.DecompressionConfiguration {
        let upstream = AsyncSequenceReader(base: self)
        return DecompressionReader(configuration: configuration, upstream: upstream)
    }
}
#endif

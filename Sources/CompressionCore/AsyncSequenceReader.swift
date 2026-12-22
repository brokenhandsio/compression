#if canImport(_Concurrency)
import _Concurrency
import AsyncStreaming
import BasicContainers
import ContainersPreview

@available(macOS 27.0, iOS 27.0, watchOS 27.0, tvOS 27.0, visionOS 27.0, *)
public struct AsyncSequenceReader<Base: AsyncSequence>: AsyncReader, ~Copyable {
    public typealias ReadElement = Base.Element
    public typealias ReadFailure = Base.Failure
    public typealias Buffer = RigidArray<Base.Element>

    var underlying: Base.AsyncIterator
    var buffer: Buffer

    public init(base: Base) {
        self.underlying = base.makeAsyncIterator()
        self.buffer = .init(capacity: 1)
    }

    public mutating func read<Return, Failure>(
        body: nonisolated(nonsending) (inout Buffer, consuming ()?) async throws(Failure) -> Return
    ) async throws(EitherError<Base.Failure, Failure>) -> Return where Failure: Error, Return: ~Copyable {
        let next: Base.Element?
        do {
            next = try await self.underlying.next(isolation: #isolation)
        } catch {
            throw .first(error)
        }

        if let next { buffer.append(next) }

        do {
            defer { buffer.removeAll() }
            return try await body(&self.buffer, next == nil ? () : nil)
        } catch {
            throw .second(error)
        }
    }
}
#endif

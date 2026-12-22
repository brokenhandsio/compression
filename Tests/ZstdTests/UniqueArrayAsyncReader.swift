import AsyncStreaming
import BasicContainers
import ContainersPreview

struct UniqueArrayAsyncReader<Element>: ~Copyable, AsyncReader {
    typealias ReadElement = Element
    typealias Buffer = UniqueArray<Element>
    typealias ReadFailure = Never
    typealias FinalElement = Void

    var storage: UniqueArray<Element>
    var didEmitFinal: Bool = false

    mutating func read<Return, Failure>(
        body: nonisolated(nonsending) (inout BasicContainers.UniqueArray<Element>, consuming Void?) async throws(Failure) -> Return
    ) async throws(AsyncStreaming.EitherError<Never, Failure>) -> Return where Failure: Error, Return: ~Copyable {
        precondition(!self.didEmitFinal, "read called after end-of-stream")
        self.didEmitFinal = true
        do {
            var uniqueArray = self.storage.clone()
            self.storage = .init()
            return try await body(&uniqueArray, .some(()))
        } catch {
            throw .second(error)
        }
    }

}

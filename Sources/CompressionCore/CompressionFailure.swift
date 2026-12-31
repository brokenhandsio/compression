public protocol CompressionFailure: Error, Equatable, Sendable, CustomStringConvertible {
    var kind: CompressionFailureKind { get }
}

@nonexhaustive
public enum CompressionFailureKind: Sendable, Equatable {
    case insufficientMemory
    case codec
}

public struct CompressionError<CodecError: Error>: CompressionFailure where CodecError: Equatable {
    public let kind: CompressionFailureKind
    public let underlying: CodecError?

    public var description: String {
        if let underlying { "\(kind): \(underlying)" } else { "\(kind)" }
    }

    public init(_ kind: CompressionFailureKind, underlying: CodecError? = nil) {
        self.kind = kind
        self.underlying = underlying
    }
}

public protocol DecompressionFailure: Error, Equatable, Sendable, CustomStringConvertible {
    var kind: DecompressionFailureKind { get }
}

@nonexhaustive
public enum DecompressionFailureKind: Sendable, Equatable {
    case corruptData
    case truncatedInput
    case unexpectedTrailingData
    case outputBufferTooSmall
    case limitExceeded
    case contentSizeMismatch(expected: Int, actual: Int)
    case insufficientMemory
    case maxDecompressedSizeExceeded
    case codec
}

public struct DecompressionError<CodecError: Error & Sendable>: DecompressionFailure where CodecError: Equatable {
    public let kind: DecompressionFailureKind
    public let underlying: CodecError?

    public var description: String {
        if let underlying { "\(kind): \(underlying)" } else { "\(kind)" }
    }

    public init(_ kind: DecompressionFailureKind, underlying: CodecError? = nil) {
        self.kind = kind
        self.underlying = underlying
    }
}

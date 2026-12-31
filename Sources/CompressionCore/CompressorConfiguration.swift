/// Algorithm-specific compression tuning. Each algorithm defines its own configuration types.
public protocol CompressorConfiguration: Sendable {
    associatedtype Algorithm: CompressionAlgorithm where Algorithm.CompressionConfiguration == Self
}

/// Size of the scratch buffer used by the `handler` and `appendingTo` helpers.
let defaultOutputBufferSize = 32 * 1024

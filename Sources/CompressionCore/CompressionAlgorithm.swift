/// A namespace for a compression format and its codecs.
///
/// Capabilities are declared by also conforming to `OneShotCompressionAlgorithm`,
/// `OneShotDecompressionAlgorithm`, `StreamingCompressionAlgorithm`, and/or
/// `StreamingDecompressionAlgorithm`.
public protocol CompressionAlgorithm: Sendable {
    associatedtype CodecError: Error & Sendable

    associatedtype CompressionConfiguration: CompressorConfiguration
    associatedtype DecompressionConfiguration: DecompressorConfiguration

    associatedtype Compressor: ~Copyable & CompressionCore.Compressor where Compressor.Configuration == CompressionConfiguration
    associatedtype Decompressor: ~Copyable & CompressionCore.Decompressor where Decompressor.Configuration == DecompressionConfiguration

    associatedtype CompressorFactory: CompressionCore.CompressorFactory
    associatedtype DecompressorFactory: CompressionCore.DecompressorFactory
}

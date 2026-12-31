public protocol CompressorFactory: Sendable {
    associatedtype Compressor: CompressionCore.Compressor & ~Copyable
    associatedtype Configuration: CompressorConfiguration

    var configuration: Configuration { get }
    var name: String { get }  // by default, configuration.name

    func makeCompressor() -> Compressor
}

public protocol FlushableCompressorFactory: CompressorFactory where Compressor: FlushableCompressor {}

public protocol DecompressorFactory: Sendable {
    associatedtype Decompressor: CompressionCore.Decompressor & ~Copyable
    associatedtype Configuration: DecompressorConfiguration

    var configuration: Configuration { get }
    var name: String { get }

    func makeDecompressor() -> Decompressor
}

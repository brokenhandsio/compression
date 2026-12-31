import CompressionCore

/// RFC 1950 zlib, RFC 1951 raw deflate, and RFC 1952 gzip, backed by libz.
public enum Deflate: CompressionAlgorithm {
    public typealias CodecError = Deflate.Error

    public struct CompressorFactory: CompressionCore.CompressorFactory {
        public typealias Compressor = Deflate.Compressor
        public typealias Configuration = Deflate.CompressionConfiguration

        public var name: String {
            switch configuration.format {
            case .gzip: "gzip"
            case .raw: "deflate"
            case .zlib: "zlib"
            }
        }

        public let configuration: Deflate.CompressionConfiguration

        init(configuration: Configuration) {
            self.configuration = configuration
        }

        public func makeCompressor() -> Deflate.Compressor {
            .init(configuration: self.configuration)
        }
    }

    public struct DecompressorFactory: CompressionCore.DecompressorFactory {
        public typealias Decompressor = Deflate.Decompressor
        public typealias Configuration = Deflate.DecompressionConfiguration

        public var name: String {
            switch configuration.format {
            case .gzip: "gzip"
            case .raw: "deflate"
            case .zlib: "zlib"
            }
        }

        public let configuration: Deflate.DecompressionConfiguration

        public init(configuration: Configuration) {
            self.configuration = configuration
        }

        public func makeDecompressor() -> Deflate.Decompressor {
            .init(configuration: self.configuration)
        }
    }
}

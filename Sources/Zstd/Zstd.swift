import CZstd
public import CompressionCore

public enum Zstd: CompressionAlgorithm {
    public typealias CodecError = Zstd.Error
    
    public struct CompressorFactory: CompressionCore.CompressorFactory {
        public typealias Compressor = Zstd.Compressor
        public typealias Configuration = Zstd.CompressionConfiguration

        public let configuration: Configuration

        public var name: String {
            "zstd"
        }

        public func makeCompressor() -> Compressor {
            .init(configuration: configuration)
        }
    }

    public struct DecompressorFactory: CompressionCore.DecompressorFactory {
        public typealias Decompressor = Zstd.Decompressor
        public typealias Configuration = Zstd.DecompressionConfiguration

        public let configuration: Configuration

        public var name: String {
            "zstd"
        }

        public func makeDecompressor() -> Decompressor {
            .init(configuration: configuration)
        }
    }
}

extension Zstd {
    @inline(__always)
    @usableFromInline
    @discardableResult
    static func check(_ result: Int) throws(Zstd.Error) -> Int {
        guard ZSTD_isError(result) == 0 else {
            throw Zstd.Error(code: result)
        }
        return result
    }
}

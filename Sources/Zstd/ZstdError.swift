import CZstd

/// Errors thrown by the zstd compressor and decompressor.
extension Zstd {
    public struct Error: Swift.Error, Hashable, Sendable {
        public let code: Int

        /// zstd couldn't allocate a context or its working memory.
        public static let memoryAllocation = Self(ZSTD_error_memory_allocation)
        /// Frame declares a window larger than `DecompressionConfiguration.windowLogMax`
        /// permits. Raise the limit if the input is trusted.
        public static let windowTooLarge = Self(ZSTD_error_frameParameter_windowTooLarge)
        /// Input ended before the frame did. The data is incomplete;
        /// retrying with a larger output buffer will not help — more input is needed.
        public static let srcSizeWrong = Self(ZSTD_error_srcSize_wrong)
        /// Caller-supplied buffer ran out of room before the operation finished.
        public static let dstSizeTooSmall = Self(ZSTD_error_dstSize_tooSmall)

        public init(code: Int) {
            self.code = code
        }

        init(_ code: ZSTD_ErrorCode) {
            self.code = Int(code.rawValue)
        }
    }
}

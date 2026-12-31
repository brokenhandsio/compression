import CZlib

extension Deflate {
    public struct Error: Swift.Error, Equatable, Hashable, Sendable {
        public let code: Int32

        public static let checksumMismatch = Self(code: 22)
        public static let unknownFormat = Self(code: 10)
        public static let windowTooLarge = Self(code: 16)

        @usableFromInline
        init(code: Int32) {
            self.code = code
        }
    }
}

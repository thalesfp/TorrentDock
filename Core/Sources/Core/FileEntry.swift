public struct FileEntry: Equatable, Sendable {
    public let index: Int
    public let path: String
    public let size: Int64

    public init(index: Int, path: String, size: Int64) {
        self.index = index
        self.path = path
        self.size = size
    }
}

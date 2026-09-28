public enum SeedingPolicy {
    public static let ratioLimit = 1.0

    public static func ratioReached(_ status: EngineStatus) -> Bool {
        guard !status.isPaused, status.state == .finished || status.state == .seeding else { return false }

        let base = max(status.downloaded, status.wantedDone)
        guard base > 0 else { return false }

        return Double(status.uploaded) / Double(base) >= ratioLimit
    }
}

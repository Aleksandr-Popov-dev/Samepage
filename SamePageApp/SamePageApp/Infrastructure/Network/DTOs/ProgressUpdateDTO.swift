nonisolated struct ProgressUpdateDTO: Encodable, Sendable {
    let status: String
    let progress: Double
    let updatedAt: String
}

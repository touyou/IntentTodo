import AppIntents

/// Drops the donations that reference a deleted todo, so the system stops suggesting
/// actions it can no longer perform.
enum TodoDonationCleanup {
    /// Returns without waiting: housekeeping must not keep an undoable intent running after
    /// it has registered its undo.
    static func discardDonations(for todo: TodoAppEntity) {
        Task {
            _ = try? await IntentDonationManager.shared.deleteDonations(
                matching: .entityIdentifiers([EntityIdentifier(for: todo)])
            )
        }
    }
}

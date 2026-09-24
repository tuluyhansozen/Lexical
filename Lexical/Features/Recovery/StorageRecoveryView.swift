import SwiftUI
import LexicalCore

/// Shown instead of the app when the persistent store cannot load. The
/// user's data is never touched without an explicit, verified-backup-gated
/// reset.
struct StorageRecoveryView: View {
    let failure: Persistence.StorageFailure
    let onRecovered: () -> Void

    @State private var showResetConfirmation = false
    @State private var statusMessage: String?

    var body: some View {
        VStack(spacing: 24) {
            Spacer()

            Image(systemName: "externaldrive.badge.exclamationmark")
                .scaledSystemFont(size: 56)
                .foregroundStyle(Color.uiAccentPrimary)
                .accessibilityHidden(true)

            Text("Storage Recovery")
                .font(.title2.weight(.bold))

            Text(failure.message)
                .font(.body)
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
                .padding(.horizontal)

            if let statusMessage {
                Text(statusMessage)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal)
            }

            Spacer()

            VStack(spacing: 12) {
                Button {
                    retry()
                } label: {
                    Text("Retry")
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(.borderedProminent)

                ShareLink(item: diagnosticText) {
                    Text("Export Diagnostic")
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(.bordered)

                Button(role: .destructive) {
                    showResetConfirmation = true
                } label: {
                    Text("Reset Local Data")
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(.bordered)
                .accessibilityIdentifier("recovery.resetButton")
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 32)
        }
        .confirmationDialog(
            "Reset Local Data?",
            isPresented: $showResetConfirmation,
            titleVisibility: .visible
        ) {
            Button("Back Up and Reset", role: .destructive) {
                resetLocalData()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(
                "A verified backup is created first. If the backup cannot be verified, nothing is deleted."
            )
        }
    }

    private var diagnosticText: String {
        """
        Lexical storage diagnostic
        Message: \(failure.message)
        Store: \(failure.storeURL?.path ?? "unknown")
        Detail: \(failure.detail)
        """
    }

    private func retry() {
        let state = Persistence.retryLoad()
        switch state {
        case .ready:
            onRecovered()
        case .failed(let failure):
            statusMessage = String(localized: "Still unavailable: \(failure.message)")
        }
    }

    private func resetLocalData() {
        guard let storeURL = failure.storeURL else {
            statusMessage = String(localized: "No store location is known; nothing was deleted.")
            return
        }
        do {
            let backup = try StorageRecoveryService.resetLocalData(
                storeURL: storeURL
            )
            statusMessage = String(localized: "Backup verified at \(backup.backupURL.lastPathComponent).")
            retry()
        } catch {
            statusMessage = String(localized: "Reset was blocked: \(error.localizedDescription) Nothing was deleted.")
        }
    }
}

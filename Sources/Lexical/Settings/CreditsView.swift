import SwiftUI

struct CreditsView: View {
    private static let credits = Credit.all()

    var body: some View {
        List(Self.credits) { credit in
            VStack(alignment: .leading, spacing: 8) {
                Text(credit.title)
                    .font(.headline)
                Text(credit.notice)
                    .font(.subheadline)
                    .foregroundStyle(Color(.softInk))
                Link(credit.license, destination: credit.licenseURL)
                    .font(.subheadline)
            }
            .listRowBackground(Color(.card))
        }
        .paperListBackground()
        .navigationTitle("Credits")
        .navigationBarTitleDisplayMode(.inline)
    }
}

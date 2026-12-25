import SwiftUI

struct CreditsView: View {
    private let credits = Credit.all()

    var body: some View {
        List(credits) { credit in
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
        .scrollContentBackground(.hidden)
        .background(Color(.paper))
        .navigationTitle("Credits")
        .navigationBarTitleDisplayMode(.inline)
    }
}

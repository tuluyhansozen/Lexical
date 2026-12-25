import Foundation

/// A source of the word list, credited as its license asks.
struct Credit: Decodable, Identifiable {
    let id: String
    let title: String
    let notice: String
    let license: String
    let licenseURL: URL

    static func all() -> [Credit] {
        guard let url = Bundle.main.url(forResource: "Acknowledgements", withExtension: "plist"),
              let data = try? Data(contentsOf: url)
        else { return [] }
        return (try? PropertyListDecoder().decode([Credit].self, from: data)) ?? []
    }
}

import LexicalCore

extension Interest {
    var title: String {
        switch self {
        case .travel: "Travel"
        case .food: "Food"
        case .nature: "Nature"
        case .animals: "Animals"
        case .science: "Science"
        case .space: "Space"
        case .technology: "Technology"
        case .history: "History"
        case .art: "Art & Design"
        case .music: "Music"
        case .film: "Film & Theater"
        case .books: "Books"
        case .sport: "Sports"
        case .games: "Games"
        case .work: "Work"
        case .friends: "Friends & Family"
        case .home: "Home & Garden"
        case .psychology: "Psychology"
        case .cities: "Cities"
        case .fashion: "Fashion"
        }
    }

    var systemImage: String {
        switch self {
        case .travel: "airplane"
        case .food: "fork.knife"
        case .nature: "leaf"
        case .animals: "pawprint"
        case .science: "atom"
        case .space: "moon.stars"
        case .technology: "desktopcomputer"
        case .history: "building.columns"
        case .art: "paintpalette"
        case .music: "music.note"
        case .film: "theatermasks"
        case .books: "books.vertical"
        case .sport: "figure.run"
        case .games: "gamecontroller"
        case .work: "briefcase"
        case .friends: "person.2"
        case .home: "house"
        case .psychology: "brain"
        case .cities: "building.2"
        case .fashion: "tshirt"
        }
    }
}

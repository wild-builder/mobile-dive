// Only fixed failure codes may enter the local timing summary.
enum SoriInputIssue: String, Codable, Sendable {
    case noKeyboard, wrongLayout, interrupted, length, characters, destination, duplicate, singleLine, unconfirmed
    @MainActor static var last: Self?
}

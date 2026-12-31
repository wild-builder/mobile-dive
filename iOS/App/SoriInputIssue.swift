// SoriDive · Wild Builder. Only the last reason is held in memory, never the text or destination.
enum SoriInputIssue {
    case noKeyboard, wrongLayout, interrupted, length, characters, destination, duplicate, singleLine, unconfirmed
    @MainActor static var last: Self?
}

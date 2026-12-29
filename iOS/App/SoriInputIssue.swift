/// Last failure only, in process memory. Never keep the text, app name or a frame.
enum SoriInputIssue {
    case length, characters, keyboard, layout, interrupted, destination, singleLine, waiting
    @MainActor static var last: Self?
}

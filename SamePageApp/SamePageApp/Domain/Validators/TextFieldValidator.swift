import Foundation

struct TextFieldValidator {
    let trim: Bool
    let rules: [TextValidator]

    func validate<Failure: Error>(_ input: String, or error: Failure) throws(Failure) -> String {
        let value = trim ? input.trimmingCharacters(in: .whitespacesAndNewlines) : input
        guard rules.allSatisfy({ $0.accepts(value) }) else { throw error }
        return value
    }

    // MARK: - Field validators

    static let required = TextFieldValidator(trim: false, rules: [.required])
    static let identifier = TextFieldValidator(trim: true, rules: [.required])
    static let email = TextFieldValidator(trim: true, rules: [.email])
    static let username = TextFieldValidator(trim: true, rules: [.length(3...32), .matches(#/[a-zA-Z0-9_]+/#)])
    static let newPassword = TextFieldValidator(trim: false, rules: [.length(8...128)])
}

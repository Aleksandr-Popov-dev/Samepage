import Testing
@testable import SamePageApp

@MainActor
struct TextFieldValidatorTests {
    @Test
    func trimsOnlyWhenRequested() throws {
        let input = " \n Reader_7 \t"
        #expect(try TextFieldValidator.identifier.validate(input, or: AuthError.missingCredentials) == "Reader_7")
        #expect(try TextFieldValidator.required.validate(input, or: AuthError.missingCredentials) == input)
        #expect(throws: AuthError.missingCredentials) {
            try TextFieldValidator.identifier.validate(" \n ", or: AuthError.missingCredentials)
        }
        #expect(TextValidator.required.accepts("") == false)
        #expect(TextValidator.required.accepts(" "))
    }

    @Test
    func combinesIndependentRulesAfterTrimming() throws {
        let validator = TextFieldValidator(trim: true, rules: [.length(2...4), .matches(#/[0-9]+/#)])
        #expect(try validator.validate(" 12 ", or: AuthError.invalidUsername) == "12")
        #expect(try validator.validate("1234", or: AuthError.invalidUsername) == "1234")
        for input in [" 1 ", "12345", "a12", "12a"] {
            #expect(throws: AuthError.invalidUsername) {
                try validator.validate(input, or: AuthError.invalidUsername)
            }
        }
    }

    @Test
    func emailRetainsCaseAndPasswordRetainsSpaces() throws {
        let email = "Reader+1@Example.COM"
        #expect(try TextFieldValidator.email.validate(" \(email) ", or: AuthError.invalidEmail) == email)
        let password = " " + String(repeating: "a", count: 6) + " "
        #expect(try TextFieldValidator.newPassword.validate(password, or: AuthError.invalidPassword) == password)
        #expect(TextValidator.length(2...2).accepts("e\u{301}"))
    }
}

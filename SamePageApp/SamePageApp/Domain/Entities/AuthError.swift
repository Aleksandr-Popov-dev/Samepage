enum AuthError: Error, Equatable {
    case missingCredentials
    case invalidEmail
    case invalidUsername
    case invalidPassword
}

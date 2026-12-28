import Foundation

enum TextValidator {
    case required
    case length(ClosedRange<Int>)
    case matches(Regex<Substring>)
    case email

    func accepts(_ value: String) -> Bool {
        switch self {
        case .required: value.isEmpty == false
        case .length(let range): range.contains(value.unicodeScalars.count)
        case .matches(let pattern): value.wholeMatch(of: pattern) != nil
        case .email: isValidEmail(value)
        }
    }

    private func isValidEmail(_ email: String) -> Bool {
        guard email.utf8.count <= 254 else { return false }
        let parts = email.split(separator: "@", omittingEmptySubsequences: false)
        guard parts.count == 2 else { return false }
        let local = parts[0].split(separator: ".", omittingEmptySubsequences: false)
        let domain = parts[1].split(separator: ".", omittingEmptySubsequences: false)
        guard domain.count > 1, domain.last?.last?.isLetter == true else { return false }
        return local.allSatisfy {
            $0.wholeMatch(of: #/[\p{L}\p{N}\p{M}!#$%&'*+/=?^_{|}~`-]+/#) != nil
        } && domain.allSatisfy {
            $0.wholeMatch(of: #/[\p{L}\p{N}](?:[\p{L}\p{N}\p{M}-]{0,61}[\p{L}\p{N}])?/#) != nil
        }
    }
}

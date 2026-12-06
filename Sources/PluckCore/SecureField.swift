/// Recognises password fields from their Accessibility role and subrole.
public enum SecureField {
    static let marker = "AXSecureTextField"

    public static func isSecure(role: String?, subrole: String?) -> Bool {
        role == marker || subrole == marker
    }
}

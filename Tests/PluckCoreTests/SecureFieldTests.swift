import Testing
@testable import PluckCore

@Suite struct SecureFieldTests {
    @Test func secureSubroleIsSecure() {
        #expect(SecureField.isSecure(role: "AXTextField", subrole: "AXSecureTextField"))
    }

    @Test func secureRoleIsSecure() {
        // Some web views report it as the role rather than the subrole.
        #expect(SecureField.isSecure(role: "AXSecureTextField", subrole: nil))
    }

    @Test func ordinaryFieldsAreNot() {
        #expect(!SecureField.isSecure(role: "AXTextField", subrole: nil))
        #expect(!SecureField.isSecure(role: "AXTextArea", subrole: "AXSearchField"))
        #expect(!SecureField.isSecure(role: nil, subrole: nil))
    }
}

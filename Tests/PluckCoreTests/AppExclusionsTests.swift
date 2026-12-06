import Testing
@testable import PluckCore

@Suite struct AppExclusionsTests {
    @Test func matchesExcludedBundleID() {
        let ex = AppExclusions(bundleIDs: ["com.example.a"])
        #expect(ex.isExcluded("com.example.a"))
        #expect(!ex.isExcluded("com.example.b"))
        #expect(!ex.isExcluded(nil))
    }

    @Test func addIgnoresDuplicatesAndBlank() {
        var ex = AppExclusions(bundleIDs: [])
        ex.add("com.example.a")
        ex.add("com.example.a")
        ex.add("")
        #expect(ex.bundleIDs == ["com.example.a"])
    }

    @Test func remove() {
        var ex = AppExclusions(bundleIDs: ["a", "b"])
        ex.remove("a")
        #expect(ex.bundleIDs == ["b"])
    }

    @Test func toggle() {
        var ex = AppExclusions(bundleIDs: [])
        ex.toggle("a")
        #expect(ex.isExcluded("a"))
        ex.toggle("a")
        #expect(!ex.isExcluded("a"))
    }

    @Test func defaultsCoverPasswordManagers() {
        #expect(AppExclusions.defaultBundleIDs.contains("com.1password.1password"))
        #expect(AppExclusions.defaultBundleIDs.contains("com.apple.keychainaccess"))
    }
}

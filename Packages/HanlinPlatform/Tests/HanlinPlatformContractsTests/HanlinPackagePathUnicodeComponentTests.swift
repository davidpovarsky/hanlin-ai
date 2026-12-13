import Foundation
import HanlinPlatformContracts
import Testing

@Suite("Literal MiniApp package path components")
struct HanlinPackagePathUnicodeComponentTests {
    enum LeadingScalar: CaseIterable, Sendable {
        case combiningAcute, zeroWidthJoiner

        var text: String {
            switch self {
            case .combiningAcute: "\u{0301}"
            case .zeroWidthJoiner: "\u{200D}"
            }
        }
    }

    @Test(arguments: LeadingScalar.allCases)
    func resolvingParentRemovesOnlyTheNamedComponent(_ scalar: LeadingScalar) throws {
        let component = scalar.text + "e\u{0301}.json"
        let slash = "container/" + component + "/../kept.txt"
        let backslash = "container\\" + component + "\\..\\kept.txt"
        let slashResult = try #require(HanlinPackagePath.normalizedRelativePath(slash))
        let backslashResult = try #require(HanlinPackagePath.normalizedRelativePath(backslash))

        #expect(Data(slashResult.utf8) == Data("container/kept.txt".utf8))
        #expect(Data(backslashResult.utf8) == Data("container/kept.txt".utf8))
    }

    @Test(arguments: LeadingScalar.allCases)
    func leadingCurrentDirectoryMarkersPreserveTheFilename(_ scalar: LeadingScalar) throws {
        let component = scalar.text + "e\u{0301}.json"
        let expected = component.precomposedStringWithCanonicalMapping
        let result = try #require(HanlinPackagePath.normalizedRelativePath("././" + component + "/"))
        let backslash = try #require(HanlinPackagePath.normalizedRelativePath(".\\.\\" + component + "\\"))

        #expect(Data(result.utf8) == Data(expected.utf8))
        #expect(Data(backslash.utf8) == Data(expected.utf8))
        #expect(HanlinPackagePath.normalizedRelativePath(result) == result)
    }

    @Test(arguments: LeadingScalar.allCases)
    func literalRootAndEmptyComponentsRemainInvalid(_ scalar: LeadingScalar) {
        let component = scalar.text + "asset.json"
        #expect(HanlinPackagePath.normalizedRelativePath("/" + component) == nil)
        #expect(HanlinPackagePath.normalizedRelativePath("\\" + component) == nil)
        #expect(HanlinPackagePath.normalizedRelativePath("parent//" + component) == nil)
        #expect(HanlinPackagePath.normalizedRelativePath(component + "\0") == nil)
    }
}

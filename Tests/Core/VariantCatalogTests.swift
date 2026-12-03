import Foundation
import HexChessCore
import Testing

/// Adding a variant is one file in `HexChessKit/Core/Variants` and one string, its name, in
/// HexChessUI's string catalog. These read the repository to hold every variant to that.
@Suite struct VariantCatalogTests {
    static let repository = URL(filePath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    static let variantsFolder = repository.appending(path: "HexChessKit/Core/Variants")
    /// Where the name of every variant lives.
    static let names = "HexChessKit/UI/Resources/Localizable.xcstrings"

    /// A line that starts `public static let name = Variant(`, as the plugin reads it: a comment
    /// that shows one is not a variant.
    static var declaration: Regex<(Substring, Substring)> {
        /^[ \t]*(?:public[ \t]+)?static[ \t]+let[ \t]+(\w+)\s*=\s*Variant\s*\(/.anchorsMatchLineEndings()
    }

    /// Each variant declared in the folder, with the file it is in.
    static func declarations() throws -> [(file: String, name: String)] {
        let files = try FileManager.default.contentsOfDirectory(atPath: variantsFolder.path).sorted()
        return try files.filter { $0.hasSuffix(".swift") }.flatMap { file in
            let source = try String(contentsOf: variantsFolder.appending(path: file), encoding: .utf8)
            return source.matches(of: declaration).map { (file, String($0.1)) }
        }
    }

    /// The plugin lists every file's variant, so a new file is all `Variant.all` needs.
    @Test func everyVariantInTheFolderIsInTheApp() throws {
        let declared = try Self.declarations()
        #expect(declared.count == Variant.all.count, "\(declared.map(\.name)) against \(Variant.all.map(\.id))")
        #expect(Set(Variant.all.map(\.id)).count == Variant.all.count, "two variants share an id")
        #expect(Variant.all.first?.id == Variant.glinski.id, "the files are listed by name")
    }

    /// Gliński's game is named where 1.x needs it: online games, iMessage, 1.x's saves and the CPU's
    /// opening book. Any other variant is named in its own file and its string, and nowhere else
    /// that ships: no menu, mode, reaction or format knows it by name.
    @Test(arguments: try declarations().filter { $0.name != "glinski" }.map { [$0.file, $0.name] })
    func isNamedOnlyInItsFileAndItsString(declaration: [String]) throws {
        let (file, name) = (declaration[0], declaration[1])
        let source = try String(contentsOf: Self.variantsFolder.appending(path: file), encoding: .utf8)
        let id = try #require(source.firstMatch(of: /id: "([^"]+)"/)?.1).description
        #expect(Variant.withID(Variant.ID(rawValue: id)) != nil)

        let mentions = try Self.shippingFiles().filter { url in
            let text = try String(contentsOf: url, encoding: .utf8)
            return [name, id].contains { text.range(of: $0, options: .caseInsensitive) != nil }
        }
        let relative = mentions.map { String($0.path.dropFirst(Self.repository.path.count + 1)) }
        #expect(relative.sorted() == ["HexChessKit/Core/Variants/\(file)", Self.names].sorted())
    }

    /// Every file of the app, its extensions and the package, but not the tests.
    private static func shippingFiles() throws -> [URL] {
        let folders = ["HexChess", "HexChessKit", "HexChessMessages", "HexChessWidgets"]
        return folders.flatMap { folder -> [URL] in
            let root = repository.appending(path: folder)
            let walk = FileManager.default.enumerator(at: root, includingPropertiesForKeys: [.isRegularFileKey])
            return (walk?.allObjects as? [URL] ?? []).filter {
                ["swift", "xcstrings", "json", "plist", "strings"].contains($0.pathExtension)
            }
        }
    }
}

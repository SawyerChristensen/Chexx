import Foundation

// Writes `Variant.all` for the VariantCatalog plugin.
//
// Arguments: the file to write, then the files of HexChessKit/Core/Variants. A variant is a line
// that starts `public static let glinski = Variant(` in one of them, outside a comment. They are
// listed in the order of their files' names.

let arguments = CommandLine.arguments.dropFirst()
guard let output = arguments.first.map(URL.init(fileURLWithPath:)) else {
    FileHandle.standardError.write(Data("usage: VariantCatalogWriter <output> <variant files>\n".utf8))
    exit(1)
}

let declaration = /^[ \t]*(?:public[ \t]+)?static[ \t]+let[ \t]+(\w+)\s*=\s*Variant\s*\(/
    .anchorsMatchLineEndings()
var names: [String] = []
for path in arguments.dropFirst().sorted(by: { ($0 as NSString).lastPathComponent < ($1 as NSString).lastPathComponent }) {
    let source = try String(contentsOfFile: path, encoding: .utf8)
    names += source.matches(of: declaration).map { String($0.1) }
}
guard !names.isEmpty else {
    FileHandle.standardError.write(Data("error: no variant found in HexChessKit/Core/Variants\n".utf8))
    exit(1)
}

let catalog = """
    // Written by the VariantCatalog plugin from the files in HexChessKit/Core/Variants.

    extension Variant {
        /// Every variant in the app, in the order of their files' names. A file in
        /// `HexChessKit/Core/Variants` that declares a variant adds it here.
        public static let all: [Variant] = [\(names.map { ".\($0)" }.joined(separator: ", "))]
    }

    """
// Unchanged, it is left alone, so HexChessCore is not compiled again for nothing.
if (try? String(contentsOf: output, encoding: .utf8)) != catalog {
    try catalog.write(to: output, atomically: true, encoding: .utf8)
}

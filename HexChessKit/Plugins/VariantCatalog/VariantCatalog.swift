import Foundation
import PackagePlugin

/// Lists every variant in `HexChessKit/Core/Variants` as `Variant.all`, so that adding a variant
/// is adding its file: nothing else in the package or the app names it.
///
/// Runs before HexChessCore compiles. `VariantCatalogWriter` reads the folder's files and writes
/// the list into the build folder, never into the repository.
@main
struct VariantCatalog: BuildToolPlugin {
    func createBuildCommands(context: PluginContext, target: Target) throws -> [Command] {
        guard let target = target as? SourceModuleTarget else { return [] }
        let variantFiles = target.sourceFiles(withSuffix: "swift")
            .map(\.url)
            .filter { $0.deletingLastPathComponent().lastPathComponent == "Variants" }
        let catalog = context.pluginWorkDirectoryURL.appending(path: "VariantCatalog.swift")
        return [
            .buildCommand(
                displayName: "Listing the variants",
                executable: try context.tool(named: "VariantCatalogWriter").url,
                arguments: [catalog.path] + variantFiles.map(\.path),
                inputFiles: variantFiles,
                outputFiles: [catalog]),
        ]
    }
}

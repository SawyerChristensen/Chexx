import Foundation
import HexChessCore
import Testing
@testable import HexChessUI

/// Every variant's pieces have a picture and a name in every language the app has, and so does
/// every variant: its name is the one string a new variant adds.
struct ArtworkTests {
    let resources = URL(filePath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .appending(path: "HexChessKit/UI/Resources")

    @MainActor @Test(arguments: Variant.all.map(\.id.rawValue))
    func everyPieceHasAPicture(variantID: String) throws {
        let variant = try #require(Variant.withID(.init(rawValue: variantID)))
        for kind in variant.pieces {
            for side in Side.allCases {
                let name = PieceImage(piece: Piece(side, kind.id), variant: variant).name
                let path = resources.appending(path: "Pieces.xcassets/\(name).imageset/Contents.json").path
                #expect(FileManager.default.fileExists(atPath: path), "\(name)")
            }
        }
    }

    @Test func everyNameIsTranslated() throws {
        let data = try Data(contentsOf: resources.appending(path: "Localizable.xcstrings"))
        let catalog = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
        let strings = try #require(catalog["strings"] as? [String: [String: Any]])
        let kinds = Set(Variant.all.flatMap(\.pieces).map(\.name))
        let variants = Variant.all.map { "variant_\($0.id.rawValue)" }
        for key in kinds.map({ "piece_\($0)" }) + Side.allCases.map(\.name) + variants {
            let languages = strings[key]?["localizations"] as? [String: Any]
            #expect(languages?.count == 34, "\(key)")
        }
    }

    @Test(arguments: Variant.all.map(\.id.rawValue))
    func everyVariantHasAName(variantID: String) throws {
        let variant = try #require(Variant.withID(.init(rawValue: variantID)))
        #expect(variant.localizedName != "variant_\(variantID)", "no string called variant_\(variantID)")
        #expect(!variant.localizedName.isEmpty)
    }
}

//
//  PieceNames.swift
//  HexChess
//
//  Created by Sawyer Christensen on 4/29/26.
//

import Foundation
import HexChessKit

enum PieceNames {
    /// Exhaustive since Phase 2 typed `PieceType`: there is no longer an unknown piece name to
    /// fall back on, so the old `default: type.capitalized` branch — which would have shown an
    /// untranslated English word to every non-English player — is gone.
    static func localized(_ type: PieceType) -> String {
        switch type {
        case .pawn:   return NSLocalizedString("piece_pawn", comment: "Chess piece name")
        case .knight: return NSLocalizedString("piece_knight", comment: "Chess piece name")
        case .bishop: return NSLocalizedString("piece_bishop", comment: "Chess piece name")
        case .rook:   return NSLocalizedString("piece_rook", comment: "Chess piece name")
        case .queen:  return NSLocalizedString("piece_queen", comment: "Chess piece name")
        case .king:   return NSLocalizedString("piece_king", comment: "Chess piece name")
        }
    }
}

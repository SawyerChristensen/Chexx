//
//  HexChessKit.swift
//  HexChessKit
//
//  Phase 5 of REFACTOR_PLAN.md.
//
//  The rules of Glinski's hexagonal chess, in a framework both the app and the HexChessMessages
//  iMessage extension link against, rather than a set of files whose target membership happened to
//  list both. That membership is why `HexChess/` could not become a synchronized folder: a
//  synchronized folder belongs to one target.
//
//  What is in here is the part with no resources and no localized strings: the domain types, the
//  move generator, the position, and the launch-time configuration and settings keys the position
//  needs to find its save files. What is *not* in here yet, and why, is written up in the plan —
//  the short version is that `Localizable.xcstrings` cannot simply move, because every
//  `NSLocalizedString` in the app resolves against `Bundle.main`.
//

import Foundation

/// The framework's own bundle, for when it ships resources of its own.
///
/// Not used yet — nothing in here loads a resource. It exists because the first thing that moves
/// in (the move sounds, a framework-side string catalog) will need it, and because reaching for
/// `Bundle.main` from inside a framework is the mistake it exists to prevent: under the extension,
/// `Bundle.main` is the extension, not the app, and not this.
public extension Bundle {
    static let kit = Bundle(for: BundleToken.self)
}

private final class BundleToken {}

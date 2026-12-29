//
//  HexChessWidgetsLiveActivity.swift
//  HexChessWidgets
//

import ActivityKit
import WidgetKit
import SwiftUI
import HexChessUI

/// An online game on the Lock Screen and in the Dynamic Island. What each shows is drawn by
/// HexChessUI (`LiveGameBanner` and the rest), where the package's tests can reach it, in the theme
/// the player had chosen when the game started.
struct GameLiveActivityWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: GameLiveActivityAttributes.self) { context in
            LiveGameBanner(game: context.state, photo: context.attributes.opponentPhoto)
                .environment(\.appTheme, context.attributes.shownTheme)
                .activityBackgroundTint(LiveGameStyle.background)
                .activitySystemActionForegroundColor(Color.white)
        } dynamicIsland: { context in
            let theme = context.attributes.shownTheme
            return DynamicIsland {
                // The board beside the camera, from the island's top: in the bottom region it
                // would start under the camera, and the island is 160 points at most.
                DynamicIslandExpandedRegion(.leading) {
                    LiveGameIslandBoard(game: context.state)
                        .environment(\.appTheme, theme)
                }
                // Too wide to fit beside the camera, so under it. Laid out first, it takes what
                // the board leaves, and the text comes up to the board.
                DynamicIslandExpandedRegion(.trailing, priority: 1) {
                    LiveGameIslandColumn(game: context.state)
                        .environment(\.appTheme, theme)
                        .dynamicIsland(verticalPlacement: .belowIfTooWide)
                }
            } compactLeading: {
                // The words after the camera say it.
                LiveGameMark(game: context.state)
                    .environment(\.appTheme, theme)
                    .accessibilityHidden(true)
            } compactTrailing: {
                LiveGameShortStatus(game: context.state)
                    .environment(\.appTheme, theme)
            } minimal: {
                LiveGameMark(game: context.state)
                    .environment(\.appTheme, theme)
            }
            .keylineTint(theme.accent)
        }
    }
}

private extension GameLiveActivityAttributes {
    /// Beige for an activity started before themes.
    var shownTheme: AppTheme { theme ?? .beige }
}

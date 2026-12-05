//
//  HexChessWidgetsLiveActivity.swift
//  HexChessWidgets
//

import ActivityKit
import WidgetKit
import SwiftUI
import HexChessUI

/// An online game on the Lock Screen and in the Dynamic Island. What each shows is drawn by
/// HexChessUI (`LiveGameBanner` and the rest), where the package's tests can reach it.
struct GameLiveActivityWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: GameLiveActivityAttributes.self) { context in
            LiveGameBanner(game: context.state, photo: context.attributes.opponentPhoto)
                .activityBackgroundTint(LiveGameStyle.background)
                .activitySystemActionForegroundColor(Color.white)
        } dynamicIsland: { context in
            DynamicIsland {
                // The board beside the camera, from the island's top: in the bottom region it
                // would start under the camera, and the island is 160 points at most.
                DynamicIslandExpandedRegion(.leading) {
                    LiveGameIslandBoard(game: context.state)
                }
                // Too wide to fit beside the camera, so under it. Laid out first, it takes what
                // the board leaves, and the text comes up to the board.
                DynamicIslandExpandedRegion(.trailing, priority: 1) {
                    LiveGameIslandColumn(game: context.state)
                        .dynamicIsland(verticalPlacement: .belowIfTooWide)
                }
            } compactLeading: {
                LiveGameMark(game: context.state)
            } compactTrailing: {
                LiveGameShortStatus(game: context.state)
            } minimal: {
                LiveGameMark(game: context.state)
            }
            .keylineTint(LiveGameStyle.accent)
        }
    }
}

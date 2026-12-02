//
//  LeaderboardView.swift
//  HexChess
//
//  Created by Sawyer Christensen on 7/22/26.
//

import SwiftUI

struct LeaderboardView: View {
    @Environment(\.colorScheme) var colorScheme
    @Environment(OnlineLobby.self) private var lobby

    @State private var entries: [LeaderboardEntry] = []
    @State private var isLoading = true
    @State private var errorMessage: String?

    var body: some View {
        VStack {
            HStack {
                Image(systemName: "trophy.fill")
                    .font(.system(.title, design: .serif).weight(.medium))
                    .foregroundColor(Color.accentColor)

                Text("Leaderboard")
                    .font(.system(.title2, design: .serif).weight(.medium))
            }
            .padding(.top)

            if isLoading {
                Spacer()
                ProgressView()
                Spacer()
            } else if let errorMessage {
                Spacer()
                Text(errorMessage)
                    .font(.body)
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
                    .padding()
                Spacer()
            } else {
                ScrollView {
                    VStack(spacing: 12) {
                        ForEach(Array(entries.enumerated()), id: \.element.id) { index, entry in
                            LeaderboardRow(
                                rank: index + 1, entry: entry, isCurrentUser: entry.id == lobby.playerID,
                                colorScheme: colorScheme)
                        }
                    }
                    .padding(.horizontal)
                    .padding(.top, 8)
                }
                .scrollBounceBehavior(.basedOnSize)
            }
        }
        .task { await load() }
        .wideScreenTextBump()
    }

    private func load() async {
        do {
            entries = try await lobby.leaderboard()
        } catch {
            print("Error loading leaderboard: \(error.localizedDescription)")
            errorMessage = "Couldn't load the leaderboard. Please try again later."
        }
        isLoading = false
    }
}

private struct LeaderboardRow: View {
    let rank: Int
    let entry: LeaderboardEntry
    let isCurrentUser: Bool
    let colorScheme: ColorScheme

    var body: some View {
        HStack {
            Text("\(rank)")
                .font(.system(.headline, design: .serif))
                .foregroundColor(.secondary)
                .frame(width: 32, alignment: .leading)

            if !entry.country.isEmpty {
                Text(Country.flagEmoji(forCode: entry.country))
                    .font(.title3)
            }

            Text(entry.name)
                .font(.system(.body, design: .serif).weight(isCurrentUser ? .bold : .regular))
                .lineLimit(1)

            Spacer()

            Text("\(entry.elo)")
                .font(.system(.headline, design: .serif))
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 10)
                .fill(isCurrentUser ? Color.accentColor.opacity(0.15) : (colorScheme == .dark ? Color.platformSystemGray5 : Color.platformSystemGray6))
        )
    }
}

import HexChessUI
import SwiftUI

/// The top of the profile: the player's picture in a hexagon, as the leaderboard shows it, and
/// their name under it.
///
/// A Game Center player's name is their Game Center name (the server names them at sign-in), with
/// nothing to edit. Their picture opens their profile in Game Center, as a tap on a
/// player's picture does in Pocket Poker. A 1.x player without Game Center names themself, with
/// the pencil beside it.
struct ProfileHeader: View {
    /// Shown when no Google account gives the player a picture.
    let gameCenterImage: PlatformImage?

    @EnvironmentObject private var account: Account
    @EnvironmentObject private var gameCenter: GameCenterManager
    @ScaledMetric(relativeTo: .title) private var avatarWidth = ProfileAvatar.width

    var body: some View {
        VStack(spacing: 12) {
            avatar
            if account.isGameCenterAccount {
                name
            } else {
                EditableName()
            }
        }
        .frame(maxWidth: .infinity)
    }

    /// The picture; for a Game Center player, the way to their own profile in Game Center. Only
    /// the hexagon takes the tap, not the corners of its frame.
    @ViewBuilder
    private var avatar: some View {
        let picture = ProfileAvatar(image: gameCenterImage, url: account.profileImageURL,
                                    name: account.displayName, width: avatarWidth)
        if account.isGameCenterAccount {
            Button(action: gameCenter.showProfile) {
                picture
                    .contentShape(FlatHexagon())
                    #if canImport(UIKit)
                    .contentShape(.hoverEffect, FlatHexagon())
                    #endif
            }
            .buttonStyle(.plain)
            .crossPlatformHoverEffect()
            .accessibilityLabel(Text("Game Center Profile"))
            .accessibilityIdentifier(A11y.Profile.picture)
        } else {
            picture
        }
    }

    private var name: some View {
        Text(verbatim: account.displayName)
            .font(.phone(.title, design: .serif, weight: .semibold))
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .accessibilityAddTraits(.isHeader)
            .accessibilityIdentifier(A11y.Profile.name)
    }
}

/// A 1.x player's own name, and the pencil that turns it into a field to change it.
private struct EditableName: View {
    @EnvironmentObject private var account: Account
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.appTheme) private var theme
    @FocusState private var focus: ProfileField?
    @State private var isEditing = false
    @State private var newName = ""

    var body: some View {
        if isEditing {
            TextField("Enter new display name", text: $newName)
                .focused($focus, equals: .displayName)
                .font(.phone(.title3, design: .serif))
                .multilineTextAlignment(.center)
                .crossPlatformTextInputAutocapitalization(.words)
                .disableAutocorrection(true)
                .textFieldStyle(.plain)
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .background(MenuBackground.track(colorScheme, theme), in: Capsule())
                .frame(maxWidth: 300)
                .onAppear { focus = .displayName }
                .onSubmit(finish)
                // Tapping away leaves the name as it was.
                .onChange(of: focus) { if focus == nil { isEditing = false } }
        } else {
            HStack(spacing: 8) {
                Text(verbatim: account.displayName)
                    .font(.phone(.title, design: .serif, weight: .semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier(A11y.Profile.name)
                Button {
                    newName = account.displayName
                    isEditing = true
                } label: {
                    Image(systemName: "pencil")
                        .font(.phone(.body, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .padding(8)
                        .background(MenuBackground.track(colorScheme, theme), in: Circle())
                }
                .buttonStyle(.plain)
                .crossPlatformHoverEffect()
                .accessibilityLabel(Text("Enter new display name"))
                .accessibilityIdentifier(A11y.Profile.editName)
            }
        }
    }

    private func finish() {
        let name = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        if !name.isEmpty { account.rename(to: name) }
        isEditing = false
        focus = nil
    }
}

/// The player's picture in a hexagon edged with the accent: Google's, else Game Center's (as
/// `Account.picture` has them), else their initial, else (a guest's) a figure.
struct ProfileAvatar: View {
    let image: PlatformImage?
    let url: URL?
    let name: String
    let width: CGFloat

    /// The profile's own picture's width, before Dynamic Type: larger on the Mac, where the
    /// profile has half a wide window and the words are larger too (`Font.phone`).
    #if os(macOS)
    static let width: CGFloat = 150
    #else
    static let width: CGFloat = 116
    #endif

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.appTheme) private var theme

    private var height: CGFloat { width * CGFloat(3).squareRoot() / 2 }

    var body: some View {
        ZStack {
            FlatHexagon().fill(MenuBackground.track(colorScheme, theme))
            picture
                .frame(width: width, height: height)
                .clipShape(FlatHexagon())
            FlatHexagon()
                .stroke(theme.accent, lineWidth: 3)
                .padding(1.5)
        }
        .frame(width: width, height: height)
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private var picture: some View {
        if let url {
            CachedAsyncImage(url: url.sharperPicture) { image in
                image
                    .resizable()
                    .scaledToFill()
            } placeholder: {
                initial
            }
        } else if let image {
            Image(platformImage: image)
                .resizable()
                .scaledToFill()
        } else {
            initial
        }
    }

    @ViewBuilder
    private var initial: some View {
        if let letter = PlayerInitial.initial(of: name) {
            Text(verbatim: letter)
                .font(.system(size: width * 0.38, weight: .semibold, design: .serif))
                .foregroundStyle(theme.words(in: colorScheme))
        } else {
            Image(systemName: "person.fill")
                .font(.system(size: width * 0.34))
                .foregroundStyle(theme.words(in: colorScheme))
        }
    }
}

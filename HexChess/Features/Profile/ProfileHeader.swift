import HexChessUI
import SwiftUI

/// The top of the profile: the player's picture in a hexagon, as the leaderboard shows it, and
/// their name under it.
///
/// A Game Center player's name is their Game Center name (the server names them at sign-in), with
/// nothing to edit. A 1.x player without Game Center names themself, with the pencil beside it.
struct ProfileHeader: View {
    /// Shown when the account has no picture of its own.
    let gameCenterImage: PlatformImage?

    @EnvironmentObject private var account: Account
    @ScaledMetric(relativeTo: .title) private var avatarWidth: CGFloat = 116

    var body: some View {
        VStack(spacing: 12) {
            ProfileAvatar(image: gameCenterImage, url: account.profileImageURL, name: account.displayName,
                          width: avatarWidth)
            if account.isGameCenterAccount {
                VStack(spacing: 4) {
                    name
                    Label("Signed in with Game Center", systemImage: "gamecontroller.fill")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            } else {
                EditableName()
            }
        }
        .frame(maxWidth: .infinity)
    }

    private var name: some View {
        Text(verbatim: account.displayName)
            .font(.system(.title, design: .serif).weight(.semibold))
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .accessibilityIdentifier(A11y.Profile.name)
    }
}

/// A 1.x player's own name, and the pencil that turns it into a field to change it.
private struct EditableName: View {
    @EnvironmentObject private var account: Account
    @Environment(\.colorScheme) private var colorScheme
    @FocusState private var focus: ProfileField?
    @State private var isEditing = false
    @State private var newName = ""

    var body: some View {
        if isEditing {
            TextField("Enter new display name", text: $newName)
                .focused($focus, equals: .displayName)
                .font(.system(.title3, design: .serif))
                .multilineTextAlignment(.center)
                .crossPlatformTextInputAutocapitalization(.words)
                .disableAutocorrection(true)
                .textFieldStyle(.plain)
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .background(MenuBackground.track(colorScheme), in: Capsule())
                .frame(maxWidth: 300)
                .onAppear { focus = .displayName }
                .onSubmit(finish)
                // Tapping away leaves the name as it was.
                .onChange(of: focus) { if focus == nil { isEditing = false } }
        } else {
            HStack(spacing: 8) {
                Text(verbatim: account.displayName)
                    .font(.system(.title, design: .serif).weight(.semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .accessibilityIdentifier(A11y.Profile.name)
                Button {
                    newName = account.displayName
                    isEditing = true
                } label: {
                    Image(systemName: "pencil")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .padding(8)
                        .background(MenuBackground.track(colorScheme), in: Circle())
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

/// The player's picture in a hexagon edged with the accent: Game Center's, else Google's, else
/// their initial, else (a guest's) a figure.
struct ProfileAvatar: View {
    let image: PlatformImage?
    let url: URL?
    let name: String
    let width: CGFloat

    @Environment(\.colorScheme) private var colorScheme

    private var height: CGFloat { width * CGFloat(3).squareRoot() / 2 }

    var body: some View {
        ZStack {
            FlatHexagon().fill(MenuBackground.track(colorScheme))
            picture
                .frame(width: width, height: height)
                .clipShape(FlatHexagon())
            FlatHexagon()
                .stroke(Color.accentColor, lineWidth: 3)
                .padding(1.5)
        }
        .frame(width: width, height: height)
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private var picture: some View {
        if let image {
            Image(platformImage: image)
                .resizable()
                .scaledToFill()
        } else if let url {
            CachedAsyncImage(url: url) { image in
                image
                    .resizable()
                    .scaledToFill()
            } placeholder: {
                initial
            }
        } else {
            initial
        }
    }

    @ViewBuilder
    private var initial: some View {
        if let letter = name.first {
            Text(verbatim: String(letter).uppercased())
                .font(.system(size: width * 0.38, weight: .semibold, design: .serif))
                .foregroundStyle(MenuButtonLabel.outlinedText(colorScheme))
        } else {
            Image(systemName: "person.fill")
                .font(.system(size: width * 0.34))
                .foregroundStyle(MenuButtonLabel.outlinedText(colorScheme))
        }
    }
}

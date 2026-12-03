import SwiftUI

/// The player's page, opened from the menu: their profile and achievements when signed in, the
/// ways to sign in when not.
struct ProfileView: View {
    @EnvironmentObject private var account: Account
    @EnvironmentObject private var gameCenter: GameCenterManager

    @State private var gameCenterImage: PlatformImage?

    var body: some View {
        VStack(spacing: 10) {
            if account.isLoggedIn {
                ProfileDetails(gameCenterImage: gameCenterImage)
            } else {
                SignInForm()
            }
        }
        .onAppear {
            gameCenter.loadGameCenterProfileImage { image in
                Task { @MainActor in // remember to switch to the main thread before updating SwiftUI state
                    self.gameCenterImage = image

                    // Share it to Firestore so opponents without a Google photo of their own
                    // can still show something in the multiplayer game view's opponent row.
                    if account.profileImageURL == nil,
                       let image = image,
                       let jpegData = image.platformJPEGData(compressionQuality: 0.5) {
                        account.setGameCenterPhoto(base64: jpegData.base64EncodedString())
                    }
                }
            }
        }
        .padding()
        .wideScreenTextBump()
    }
}

/// The text fields on the profile page, in the order the keyboard moves through them.
enum ProfileField: Hashable {
    case email
    case password
    case displayName
}

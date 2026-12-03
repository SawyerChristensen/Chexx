import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

/// The achievements on the profile page, each with a star once earned. Hidden while the keyboard
/// is up, so the display name being edited stays in view.
struct AchievementList: View {
    @EnvironmentObject private var achievementManager: AchievementManager
    @ScaledMetric private var achievementStarWidth: CGFloat = 32
    @ScaledMetric private var achievementColumnMinWidth: CGFloat = 320

    @State private var isKeyboardVisible = false

    var body: some View {
        VStack(spacing: 20) {
            if !isKeyboardVisible {
                HStack {
                    Image(systemName: "trophy.fill")
                        .font(.system(.title, design: .serif).weight(.medium))
                        .foregroundColor(Color.accentColor)

                    Text("Achievements")
                        .font(.system(.title2, design: .serif).weight(.medium))
                }

                ScrollView {
                    // Adaptive columns: one on a phone, two or more once the width allows
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: achievementColumnMinWidth), spacing: 20)], spacing: 0) {
                        ForEach(achievementManager.achievements) { achievement in
                            row(achievement)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .scrollBounceBehavior(.basedOnSize)
            }
        }
        .onAppear {
            achievementManager.loadUserAchievements()

            #if canImport(UIKit)
            NotificationCenter.default.addObserver(forName: UIResponder.keyboardWillShowNotification, object: nil, queue: .main) { _ in
                isKeyboardVisible = true
            }
            NotificationCenter.default.addObserver(forName: UIResponder.keyboardWillHideNotification, object: nil, queue: .main) { _ in
                isKeyboardVisible = false
            }
            #endif
        }
        .onDisappear {
            #if canImport(UIKit)
            NotificationCenter.default.removeObserver(self, name: UIResponder.keyboardWillShowNotification, object: nil)
            NotificationCenter.default.removeObserver(self, name: UIResponder.keyboardWillHideNotification, object: nil)
            #endif
        }
    }

    private func row(_ achievement: Achievement) -> some View {
        HStack {
            VStack(alignment: .leading) {
                Text(achievement.title)
                    .font(.system(.title3, design: .serif).weight(.medium))

                Text(achievement.description)
                    .font(.body)
            }

            Spacer()

            // Show a filled star if unlocked, otherwise an empty star
            Image(systemName: achievement.isUnlocked ? "star.fill" : "star")
                .foregroundColor(.yellow)
                .font(.title2)
                .frame(width: achievementStarWidth)
                .accessibilityLabel(LocalizedStringKey(achievement.isUnlocked ? "Unlocked" : "Locked"))
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
    }
}

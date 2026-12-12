package com.owlorchard.hexchess

import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.Typeface
import androidx.compose.runtime.staticCompositionLocalOf
import java.io.ByteArrayOutputStream

/// Where games nearby begin: Join › Bluetooth asks it for a `NearbyMatch` that is looking.
///
/// `AppComposition` chooses the link: Bluetooth, or under UI test, which has none, a room in memory
/// where someone else is always looking (`pretend()`).
///
/// - Parameters:
///   - makeLink: a link advertising the token it is given, if it advertises at all.
///   - name: the name this player goes by, if any, for the other player to see.
///   - photo: this player's photo as it is sent (`NearbyPhoto`), if any.
class NearbyLobby(
    private val makeLink: (token: String) -> NearbyLink,
    private val name: () -> String?,
    private val photo: () -> ByteArray? = { null },
    private val defaults: UserDefaults = UserDefaults.standard,
) {
    /// A match that has started looking for someone.
    fun search(): NearbyMatch {
        val token = NearbyMatch.newToken()
        val match = NearbyMatch(
            token = token, name = name(), photo = photo(), variant = VariantPicker.chosen(defaults),
            link = makeLink(token),
        )
        match.start()
        return match
    }

    companion object {
        /// Over Bluetooth, under the name the player signed in with, and with their profile's picture.
        fun bluetooth(account: Account): NearbyLobby = NearbyLobby(
            makeLink = { BluetoothLink(token = it) },
            name = { name(of = account) },
            photo = { account.nearbyPhoto },
        )

        /// The name another player is shown for `account`'s player, if they have signed in with one,
        /// ending in their flag: the hello carries no country of its own (`Country.name`).
        fun name(of: Account): String? {
            val account = of
            if (!account.isLoggedIn || account.displayName.isEmpty()) return null
            return Country.name(account.displayName, withFlagOf = account.country)
        }

        /// In memory, with someone else always looking in the same room, who plays Black and never
        /// moves: for UI tests, which have no Bluetooth.
        fun pretend(): NearbyLobby {
            val room = PretendRoom()
            return NearbyLobby(makeLink = { room.link(token = it) }, name = { null })
        }
    }
}

/// The Swift's `@Environment(NearbyLobby.self)`: `AppComposition` puts the app's one there. Until
/// it has, and in a `@Preview`, a lobby that looks in an empty room in memory and finds nobody.
val LocalNearbyLobby = staticCompositionLocalOf {
    NearbyLobby(makeLink = { NearbyAir().link() }, name = { null })
}

/// The room `NearbyLobby.pretend()` looks in. The highest token there is, so the other player is
/// always Black.
private class PretendRoom {
    /// Kept here, as the Swift's is, with the match that looks in it.
    private var air: NearbyAir? = null
    private var other: NearbyMatch? = null

    fun link(token: String): NearbyLink {
        other?.leave()
        val air = NearbyAir()
        val other = NearbyMatch(
            token = "f".repeat(16), name = name,
            photo = madeUpAvatar(initial = name.take(1), hue = 0.6), variant = Variant.glinski,
            link = air.link(),
        )
        other.start()
        this.air = air
        this.other = other
        return air.link()
    }

    /// The Swift's `AppEnvironment.madeUpAvatar(initial:hue:)`: a letter on a colour, as a JPEG.
    // ANDROID: drawn here, the Android `AppEnvironment` having none; nil where it cannot be drawn.
    private fun madeUpAvatar(initial: String, hue: Double): ByteArray? = runCatching {
        val side = 128
        val bitmap = Bitmap.createBitmap(side, side, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(bitmap)
        canvas.drawColor(Color.HSVToColor(floatArrayOf((hue * 360).toFloat(), 0.5f, 0.75f)))
        val paint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = Color.WHITE
            textSize = 64f
            textAlign = Paint.Align.CENTER
            typeface = Typeface.create(Typeface.DEFAULT, Typeface.BOLD)
        }
        canvas.drawText(initial, side / 2f, side / 2f - (paint.descent() + paint.ascent()) / 2, paint)
        val data = ByteArrayOutputStream()
        bitmap.compress(Bitmap.CompressFormat.JPEG, 75, data)
        data.toByteArray()
    }.getOrNull()

    companion object {
        const val name = "Ada"
    }
}

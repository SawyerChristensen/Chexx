package com.owlorchard.hexchess

import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.Rect
import java.io.ByteArrayOutputStream
import kotlin.math.min
import kotlin.math.roundToInt

/// A player's photo as it goes to the player nearby: small, since every byte goes phone to phone
/// over Bluetooth, as Pocket Poker's nearby tables send theirs.
///
/// It is the profile's picture: the Google account's where one is linked, made when the server
/// names a new one (`Account.keepGooglePicture`), else the Play Games photo (the iPhone's Game
/// Center photo, `Account.keepNearbyPhoto`). Both are kept on the device, since games nearby may
/// be played with no internet, where neither could be loaded.
object NearbyPhoto {
    /// Pixels square: it is shown 40 points across.
    const val side = 112

    /// The bytes it is made to fit in, at the best quality that does.
    const val budget = 3 * 1024

    /// The most pixels across that a photo from another device may be.
    const val widest = 512

    /// The middle square of `photo`, as it is sent. Nil if it cannot be made small enough to send.
    fun jpeg(from: Bitmap): ByteArray? {
        var smallest: ByteArray? = null
        for (quality in listOf(0.7, 0.6, 0.5, 0.4)) {
            val data = squareJPEG(from, side = side, quality = quality) ?: return null
            if (data.size <= budget) return data
            smallest = data
        }
        return smallest?.takeIf { it.size <= NearbyMessage.photoLimit }
    }

    /// Whether what another device sent is a picture no bigger than any phone sends. Asked before
    /// anything draws it, since a few bytes can claim to be a picture too big to open.
    ///
    /// Read from the picture's own first bytes, with nothing of Android's, so that it is the same
    /// in a test on a Mac: a JPEG, which every phone sends, or a PNG. (The iPhone asks ImageIO,
    /// which knows more kinds; no phone sends them.)
    fun accepts(data: ByteArray): Boolean {
        if (data.size > NearbyMessage.photoLimit) return false
        val (width, height) = size(data) ?: return false
        return width in 1..widest && height in 1..widest
    }

    /// How many pixels across and down the picture says it is, if it is a JPEG or a PNG.
    internal fun size(data: ByteArray): Pair<Int, Int>? {
        fun byte(at: Int) = data[at].toInt() and 0xFF
        fun short(at: Int) = (byte(at) shl 8) or byte(at + 1)
        // PNG: its signature, then the IHDR chunk, which starts with the width and the height.
        val png = intArrayOf(0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A)
        if (data.size >= 24 && png.indices.all { byte(it) == png[it] }) {
            if (short(16) != 0 || short(20) != 0) return Pair(Int.MAX_VALUE, Int.MAX_VALUE)
            return Pair(short(18), short(22))
        }
        // JPEG: segments, each a marker and its length, until a start of frame, which holds them.
        if (data.size < 4 || byte(0) != 0xFF || byte(1) != 0xD8) return null
        var at = 2
        while (at + 3 < data.size) {
            if (byte(at) != 0xFF) return null
            val marker = byte(at + 1)
            when {
                // Padding before a marker.
                marker == 0xFF -> at += 1
                // Markers with nothing after them.
                marker == 0x01 || marker in 0xD0..0xD8 -> at += 2
                // The picture's own bytes, or its end, before any frame.
                marker == 0xD9 || marker == 0xDA -> return null
                marker in 0xC0..0xCF && marker != 0xC4 && marker != 0xC8 && marker != 0xCC -> {
                    if (at + 8 >= data.size) return null
                    return Pair(short(at + 7), short(at + 5))
                }
                else -> at += 2 + short(at + 2)
            }
        }
        return null
    }

    /// The middle square of the image, `side` pixels across, as a JPEG. On white: a photo with
    /// clear corners would otherwise get black ones. (The Swift's `CGImage.squareJPEG`.)
    private fun squareJPEG(photo: Bitmap, side: Int, quality: Double): ByteArray? {
        val length = min(photo.width, photo.height)
        if (length <= 0) return null
        val left = (photo.width - length) / 2
        val top = (photo.height - length) / 2
        val scaled = Bitmap.createBitmap(side, side, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(scaled)
        canvas.drawColor(Color.WHITE)
        canvas.drawBitmap(
            photo, Rect(left, top, left + length, top + length), Rect(0, 0, side, side),
            Paint(Paint.FILTER_BITMAP_FLAG or Paint.ANTI_ALIAS_FLAG),
        )
        val data = ByteArrayOutputStream()
        val written = scaled.compress(Bitmap.CompressFormat.JPEG, (quality * 100).roundToInt(), data)
        scaled.recycle()
        return if (written) data.toByteArray() else null
    }
}

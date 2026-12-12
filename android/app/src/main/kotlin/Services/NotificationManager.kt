package com.owlorchard.hexchess

import android.Manifest
import android.annotation.SuppressLint
import android.app.NotificationChannel
import android.app.PendingIntent
import android.content.ContentResolver
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.media.AudioAttributes
import android.net.Uri
import android.os.Build
import androidx.activity.ComponentActivity
import androidx.activity.result.ActivityResultLauncher
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.ui.graphics.toArgb
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import androidx.core.content.ContextCompat
import androidx.core.graphics.drawable.IconCompat
import kotlin.math.max
import kotlin.math.roundToInt
import kotlin.coroutines.resume
import kotlinx.coroutines.launch
import kotlinx.coroutines.suspendCancellableCoroutine

/// Whether the app may post notifications, as `UNUserNotificationCenter` says it on the iPhone.
///
/// ANDROID: the system tells "never asked" and "refused" apart only while its prompt can still be
/// shown, so that the app has asked is the app's to remember (`NotificationManager.askedKey`).
enum class UNAuthorizationStatus { notDetermined, denied, authorized }

// Notification permission handling, the channels the app's notifications are posted on, plus
// remote (push) notification registration. The resulting device token goes to the Hex Chess
// server (`Account.setDeviceToken`), which sends it the opponent's-move alerts.
//
// ANDROID: the Swift's is a struct of static functions; here an object. A notification's sound
// is its channel's on Android 8 and later, so each `Sound` has a channel of its own, made the
// first time anything asks about notifications. The iPhone shows a notification the app or the
// server hands it; here the app puts each before the player itself (`post`): the daily puzzle's
// reminder when its alarm comes round (`PuzzleReminderAlarms`), and a game's when Google's push
// brings it, once there is one.
object NotificationManager {
  /// The sounds the app's own notifications play: resources (`res/raw`, written at build time by
  /// `tools/import_apple_resources.py`), where a channel looks for its sound. The raw value is
  /// the iPhone's file name, which the server's push names.
  enum class Sound(val rawValue: String, val resource: String, val channel: String) {
    /// A move online, the piece put down, which the server names in its push
    /// (`Backend/cloudflare/src/push/push.ts`).
    move("notification_move.caf", resource = "notification_move", channel = "moves.1"),

    /// The opponent resigned, which the server names too, and the day's puzzle is ready
    /// (`PuzzleReminders`): the game's win.
    win("notification_win.caf", resource = "notification_win", channel = "wins.1");

    companion object {
      val allCases: List<Sound> get() = entries
      fun fromRaw(rawValue: String): Sound? = entries.firstOrNull { it.rawValue == rawValue }
    }
  }

  /// Told this device's push token each time one is fetched: `AppComposition` hands it to
  /// `Account.setDeviceToken`, as the iPhone's `AppDelegate` does with APNs' token.
  var onDeviceToken: (String) -> Unit = {}

  /// `completion` runs on the main thread. Offline there is no push: no server would hear of the
  /// token.
  ///
  /// ANDROID: Android 13's prompt, through the activity on screen; before Android 13 there is no
  /// prompt, and notifications are allowed until the player turns them off in Settings.
  fun requestAuthorization(completion: (Boolean) -> Unit) {
    Platform.scope.launch {
      val context = Platform.context
      createChannels(context)
      if (needsPermission && !isGranted(context)) {
        // Nothing on screen to ask through: not asked, and still to ask.
        val activity = Platform.currentActivity
        if (activity != null) {
          ask(activity)
          UserDefaults.standard.set(true, forKey = askedKey)
        }
      }
      val granted = currentStatus(context) == UNAuthorizationStatus.authorized
      if (granted && !AppEnvironment.isOffline) registerForRemoteNotifications()
      completion(granted)
    }
  }

  /// `completion` runs on the main thread.
  fun authorizationStatus(completion: (UNAuthorizationStatus) -> Unit) {
    Platform.scope.launch { completion(currentStatus(Platform.context)) }
  }

  /// Fetches this device's push token and hands it on (`onDeviceToken`). Also at each launch
  /// where notifications are allowed already: a token can change, after a reinstall say.
  fun registerForRemoteNotifications() {
    if (AppEnvironment.isOffline) return
    Platform.scope.launch { deviceToken()?.let { onDeviceToken(it) } }
  }

  /// This device's push token, which the server sends an online game's notifications to
  /// (`PUT /v1/me/devices/<token>`, with `kind: "fcm"`).
  ///
  // ANDROID: Firebase Cloud Messaging is not set up, so there is no token: nil, and the server is
  // told of no device, until Firebase Messaging is added (a `google-services.json`, the
  // `firebase-messaging` dependency and a `FirebaseMessagingService` that posts what arrives on
  // `Sound`'s channels). Then: `FirebaseMessaging.getInstance().token.await()`.
  @Suppress("RedundantSuspendModifier")
  suspend fun deviceToken(): String? = null

  /// The channels the app's notifications are posted on, named in the player's language. Making
  /// one that exists already changes nothing but its name.
  fun createChannels(context: Context = Platform.context) {
    val manager = context.getSystemService(android.app.NotificationManager::class.java) ?: return
    val sounds = AudioAttributes.Builder()
      .setUsage(AudioAttributes.USAGE_NOTIFICATION)
      .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
      .build()
    for (sound in Sound.entries) {
      val name = when (sound) {
        Sound.move -> L("Online Turn Notification")
        Sound.win -> L("Daily Puzzle Reminder")
      }
      val channel = NotificationChannel(sound.channel, name, android.app.NotificationManager.IMPORTANCE_DEFAULT)
      @Suppress("DiscouragedApi")
      val resource = context.resources.getIdentifier(sound.resource, "raw", context.packageName)
      // Without the file, the phone's own sound, and nothing fails.
      if (resource != 0) {
        val uri = Uri.Builder().scheme(ContentResolver.SCHEME_ANDROID_RESOURCE).authority(context.packageName).appendPath(resource.toString()).build()
        channel.setSound(uri, sounds)
      }
      manager.createNotificationChannel(channel)
    }
  }

  /// Whether a notification posted now would be shown: Android 13's permission is given, and the
  /// player has not turned the app's notifications off in the phone's Settings.
  fun isAuthorized(context: Context = Platform.context): Boolean =
    isGranted(context) && NotificationManagerCompat.from(context).areNotificationsEnabled()

  /// Puts a notification before the player now, sounding as `sound` (on its channel). A tap
  /// starts the app's window with `opening`, which says what the tap is for (`AppDelegate.open`).
  /// One with the `identifier` of another still showing takes its place. Without the player's
  /// yes, nothing is shown and nothing fails, as on the iPhone.
  @SuppressLint("MissingPermission")
  fun post(identifier: String, title: String, body: String, sound: Sound, opening: Intent, context: Context = Platform.context) {
    if (!isAuthorized(context)) return
    createChannels(context)
    val tap = PendingIntent.getActivity(
      context, identifier.hashCode(), opening, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
    )
    val notification = NotificationCompat.Builder(context, sound.channel)
      .setSmallIcon(smallIcon(context))
      // The king and the app's name over the words, in the chosen theme's accent.
      .setColor(AppTheme.chosen().words(dark = false).toArgb())
      .setContentTitle(title)
      .setContentText(body)
      .setStyle(NotificationCompat.BigTextStyle().bigText(body))
      // Gone once tapped.
      .setAutoCancel(true)
      .setContentIntent(tap)
      .build()
    try {
      NotificationManagerCompat.from(context).notify(identifier, notificationID, notification)
    } catch (_: SecurityException) {
      // The permission went between the check and the post.
    }
  }

  /// The status bar's icon, made once.
  private var king: IconCompat? = null

  private fun smallIcon(context: Context): IconCompat {
    king?.let { return it }
    val icon = NotificationIcon.king(context)?.let { IconCompat.createWithBitmap(it) }
      ?: IconCompat.createWithResource(context, R.drawable.ic_launcher_monochrome)
    king = icon
    return icon
  }

  private fun currentStatus(context: Context): UNAuthorizationStatus = when {
    isAuthorized(context) -> UNAuthorizationStatus.authorized
    needsPermission && !isGranted(context) && !UserDefaults.standard.bool(forKey = askedKey) -> UNAuthorizationStatus.notDetermined
    else -> UNAuthorizationStatus.denied
  }

  /// Android 13's prompt, and its answer.
  private suspend fun ask(activity: ComponentActivity): Boolean = suspendCancellableCoroutine { answer ->
    lateinit var launcher: ActivityResultLauncher<String>
    launcher = activity.activityResultRegistry.register(permissionRequestKey, ActivityResultContracts.RequestPermission()) { granted ->
      launcher.unregister()
      if (answer.isActive) answer.resume(granted)
    }
    answer.invokeOnCancellation { launcher.unregister() }
    launcher.launch(Manifest.permission.POST_NOTIFICATIONS)
  }

  /// Whether the player has been asked: the app's to remember.
  private const val askedKey = "notifications.asked"

  /// Every notification is told apart by its identifier, as its tag; the number is the same.
  private const val notificationID = 0
  private const val permissionRequestKey = "NotificationManager.permission"

  private val needsPermission: Boolean get() = Build.VERSION.SDK_INT >= 33

  /// Android 13's permission to post notifications. Below it there's none to grant.
  private fun isGranted(context: Context): Boolean =
    !needsPermission || ContextCompat.checkSelfPermission(context, Manifest.permission.POST_NOTIFICATIONS) == PackageManager.PERMISSION_GRANTED
}

/// The king alone, for the status bar and a notification's corner: the launcher icon's one-colour
/// layer, cut down to the king, who is under half its width there and would be drawn a few points
/// tall.
object NotificationIcon {
  /// The king, at a status bar icon's size (24 dp). Nil if the layer cannot be read.
  fun king(context: Context): Bitmap? = try {
    val layer = BitmapFactory.decodeResource(context.resources, R.drawable.ic_launcher_monochrome)
    val pixels = IntArray(layer.width * layer.height)
    layer.getPixels(pixels, 0, layer.width, 0, 0, layer.width, layer.height)
    inked(pixels, width = layer.width, height = layer.height)?.let { drawn ->
      val box = square(round = drawn, width = layer.width, height = layer.height)
      val size = max(1, (24 * context.resources.displayMetrics.density).roundToInt())
      Bitmap.createScaledBitmap(Bitmap.createBitmap(layer, box.left, box.top, box.side, box.side), size, size, true)
    }
  } catch (_: Exception) {
    null
  }

  /// A square of a picture, by its top left corner and its side, in pixels.
  data class Box(val left: Int, val top: Int, val side: Int)

  /// The pixels drawn on, from first to last each way: `left, top, right, bottom`, the last two
  /// one past the end. Nil where nothing is drawn. `pixels` are ARGB, a row after a row.
  fun inked(pixels: IntArray, width: Int, height: Int): IntArray? {
    var left = width
    var top = height
    var right = 0
    var bottom = 0
    for (y in 0 until height) {
      for (x in 0 until width) {
        // Drawn on at all: the faintest edge of the shape counts.
        if ((pixels[y * width + x] ushr 24) < 16) continue
        if (x < left) left = x
        if (x >= right) right = x + 1
        if (y < top) top = y
        if (y >= bottom) bottom = y + 1
      }
    }
    return if (right <= left || bottom <= top) null else intArrayOf(left, top, right, bottom)
  }

  /// The smallest square round `round` (`inked`'s answer) with its middle on the picture's own,
  /// kept inside a picture `width` by `height`.
  fun square(round: IntArray, width: Int, height: Int): Box {
    val side = minOf(maxOf(round[2] - round[0], round[3] - round[1]), width, height)
    val left = ((round[0] + round[2] - side) / 2).coerceIn(0, width - side)
    val top = ((round[1] + round[3] - side) / 2).coerceIn(0, height - side)
    return Box(left = left, top = top, side = side)
  }
}

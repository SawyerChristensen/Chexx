package com.owlorchard.hexchess

import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.util.Log
import android.util.LruCache
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.runtime.staticCompositionLocalOf
import java.io.File
import java.security.MessageDigest
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.withContext
import okhttp3.CacheControl
import okhttp3.OkHttpClient
import okhttp3.Request

/// Profile and opponent pictures, kept in memory for this run and on disk across launches, so a
/// fresh launch shows a picture at once instead of after a download; only a new URL downloads
/// again. `AppComposition` makes the one the app uses and hands it to the views.
///
/// A picture's link is a `String` here, whatever it was kept as: `image(url)`, `insert(image, url)`
/// and `load(url)` are the Swift's `image(for:)`, `insert(_:for:)` and `load(_:)`.
///
/// - Parameter directory: where the pictures are kept between launches; nil keeps them in memory
///   only.
class ImageCache(directory: File? = defaultDirectory()) {
  /// ANDROID: `NSCache` lets go of pictures as memory runs short; this keeps the last hundred.
  private val cache = LruCache<String, PlatformImage>(100)
  private val diskCacheDirectory: File? = directory

  init {
    try {
      directory?.mkdirs()
    } catch (_: Exception) {
    }
  }

  /// The picture in memory, if it is there: nothing is read from disk, so a view may ask as it
  /// is drawn.
  fun remembered(url: String): PlatformImage? = cache.get(url)

  fun image(url: String): PlatformImage? {
    cache.get(url)?.let { return it }
    val image = try {
      diskCacheFile(url)?.takeIf { it.isFile }?.let { BitmapFactory.decodeFile(it.path) }
    } catch (_: Exception) {
      null
    } ?: return null
    cache.put(url, image)
    return image
  }

  fun insert(image: PlatformImage, url: String) {
    cache.put(url, image)
    val file = diskCacheFile(url) ?: return
    try {
      file.outputStream().use { image.compress(Bitmap.CompressFormat.JPEG, 90, it) }
    } catch (_: Exception) {
    }
  }

  /// The picture at `url`, from the cache or else downloaded, and then kept. Nil if it cannot be
  /// loaded.
  suspend fun load(url: String): PlatformImage? {
    cache.get(url)?.let { return it }
    withContext(Dispatchers.IO) { image(url) }?.let { return it }
    val downloaded = download(url) ?: return null
    withContext(Dispatchers.IO) { insert(downloaded, url) }
    return downloaded
  }

  // A `String`'s `hashCode` could name two links alike, so the link is hashed here: the file's
  // name is the same across launches, as the Swift's is.
  private fun diskCacheFile(url: String): File? {
    val directory = diskCacheDirectory ?: return null
    val digest = MessageDigest.getInstance("SHA-256").digest(url.toByteArray(Charsets.UTF_8))
    return File(directory, digest.joinToString("") { "%02x".format(it) })
  }

  companion object {
    private val client by lazy { OkHttpClient() }

    private fun defaultDirectory(): File? =
      if (Platform.isInstalled) File(Platform.context.cacheDir, "ImageCache") else null

    /// Downloads the picture at `url`, trying three times.
    ///
    /// A transient failure (bad network at the moment the picture was asked for) shouldn't blank it
    /// for good, since the URL is often stable across app sessions (e.g. Google's avatar URL is the
    /// same every sign-in) and nothing else would ever trigger another attempt. So it retries a
    /// couple of times with a short backoff before giving up.
    suspend fun download(url: String): PlatformImage? {
      for (attempt in 0 until 3) {
        if (attempt > 0) delay(500L * attempt)
        // Past any HTTP cache: a transient failure can otherwise get cached as the "response" for
        // this URL, permanently blanking the image on every future load.
        val downloaded = withContext(Dispatchers.IO) {
          try {
            val request = Request.Builder().url(url).cacheControl(CacheControl.FORCE_NETWORK).build()
            client.newCall(request).execute().use { response ->
              val data = if (response.code == 200) response.body.bytes() else null
              data?.let { BitmapFactory.decodeByteArray(it, 0, it.size) }
                ?: null.also { Log.w("ImageCache", "failed to decode image from $url (attempt ${attempt + 1})") }
            }
          } catch (error: Exception) {
            Log.w("ImageCache", "failed to load $url (attempt ${attempt + 1}): ${error.message}")
            null
          }
        }
        if (downloaded != null) return downloaded
      }
      return null
    }
  }
}

/// Where `CachedAsyncImage` keeps pictures: the Swift's `\.imageCache`. Without one it downloads
/// them every time.
val LocalImageCache = staticCompositionLocalOf<ImageCache?> { null }

/// Drop-in AsyncImage replacement that keeps downloaded images in the environment's
/// `ImageCache`, so profile/opponent pictures don't re-download every time their view
/// reappears.
///
/// `content` is handed the picture itself, to draw with `Image(platformImage = …)`.
@Composable
fun CachedAsyncImage(
  url: String?,
  content: @Composable (PlatformImage) -> Unit,
  placeholder: @Composable () -> Unit,
) {
  val cache = LocalImageCache.current
  // A picture already in memory is there from the first frame, with no placeholder before it.
  var uiImage by remember(url) { mutableStateOf(url?.let { cache?.remembered(it) }) }
  LaunchedEffect(url) {
    if (url == null) {
      uiImage = null
      return@LaunchedEffect
    }
    val loaded = if (cache != null) cache.load(url) else ImageCache.download(url)
    if (loaded != null) uiImage = loaded
  }
  val shown = uiImage
  if (shown != null) content(shown) else placeholder()
}

/// A Google picture's link asks for one 96 pixels wide (`=s96-c`), soft in the profile's
/// hexagon: this asks for one four times as wide. Any other link stays as it is.
val String.sharperPicture: String get() = replace("=s96-c", "=s384-c")

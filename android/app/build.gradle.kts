plugins {
  alias(libs.plugins.android.application)
  alias(libs.plugins.compose.compiler)
  alias(libs.plugins.kotlin.serialization)
}

android {
  namespace = "com.owlorchard.hexchess"
  // Compose asks for 37.1 or later to compile against; the app still targets Android 17.
  compileSdk {
    version = release(37) { minorApiLevel = 2 }
  }
  defaultConfig {
    applicationId = "com.owlorchard.hexchess"
    // Android 10, as Pocket Poker: a view's `blur` and `shadow` (Platform/SwiftUI/Views.kt) ask for 12,
    // and are left off below it.
    minSdk = 29
    targetSdk = 37
    // The iOS app's version, which this is a port of.
    versionCode = 1
    versionName = "2.0"
    // Which server (CLAUDE.md, "Which server"): staging for Debug and, until launch day, Release
    // too (phase C6 of docs/CLOUDFLARE_PLAN.md). On launch day Release's turns to
    // https://hexchess.owlorchard.com/v1 (in `release` below); nothing else changes.
    buildConfigField("String", "HEXCHESS_SERVER_URL", "\"https://hexchess-staging.owlorchard.com/v1\"")
  }

  buildTypes {
    release {
      // R8 drops what the app never calls (most of Material's icon set: 60 MB of the debug build)
      // and the resources nothing names (`res/raw/keep.xml` lists those found by name alone).
      isMinifyEnabled = true
      isShrinkResources = true
      proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"), "proguard-rules.pro")
      // Signed with the debug key until there is an upload key (android/TO DO.md, section 7), so
      // that a release build can be installed and tried. A build signed so never goes to Play.
      signingConfig = signingConfigs.getByName("debug")
    }
  }
  compileOptions {
    sourceCompatibility = JavaVersion.VERSION_17
    targetCompatibility = JavaVersion.VERSION_17
  }
  buildFeatures {
    compose = true
    aidl = false
    buildConfig = true
    shaders = false
  }

  // The app's own unit tests (app/src/test) run on this Mac's JVM: a call into Android there
  // (a log line) answers nothing instead of throwing.
  testOptions {
    unitTests.isReturnDefaultValues = true
  }

  packaging {
    resources {
      excludes += "/META-INF/{AL2.0,LGPL2.1}"
    }
  }
}

dependencies {
  implementation(project(":core"))

  val composeBom = platform(libs.androidx.compose.bom)
  implementation(composeBom)

  implementation(libs.androidx.core.ktx)
  implementation(libs.androidx.lifecycle.runtime.ktx)
  implementation(libs.androidx.lifecycle.runtime.compose)
  implementation(libs.androidx.lifecycle.process)
  implementation(libs.androidx.activity.compose)
  implementation(libs.androidx.window)

  // Compose. The board and its pieces are drawn by the app itself with `foundation`; the chrome
  // round it — the navigation bar and rail, buttons, sheets, switches, dialogs — is Material 3, as
  // Android users know it (Design/Theme.kt). The version is the BOM's.
  implementation(libs.androidx.compose.ui)
  implementation(libs.androidx.compose.ui.text)
  implementation(libs.androidx.compose.foundation)
  implementation(libs.androidx.compose.animation)
  implementation(libs.androidx.compose.material3)
  implementation(libs.androidx.compose.ui.tooling.preview)
  // Icons, to stand in for SF Symbols (Platform/Symbols.kt).
  implementation(libs.androidx.compose.material.icons.extended)
  debugImplementation(libs.androidx.compose.ui.tooling)

  implementation(libs.kotlinx.coroutines.android)
  implementation(libs.kotlinx.serialization.json)
  implementation(libs.okhttp)

  // Google's side of the phone: Play Games Services (sign-in with no sign-in page, and the
  // achievements, as Game Center on the iPhone) and the in-app review prompt.
  implementation(libs.play.services.games.v2)
  implementation(libs.play.review.ktx)

  testImplementation(libs.junit)
  testImplementation(libs.kotlinx.coroutines.test)
}

// The iOS project, whose fixtures the tests read where they are (PORTING.md §2).
tasks.withType<Test>().configureEach {
  systemProperty("hexchess.repo", providers.gradleProperty("appleRepo").getOrElse(rootProject.projectDir.parentFile.path))
}

// The iOS app's art, sounds and translations, read from where the iOS project keeps them and
// written out as this app's assets before every build (tools/import_apple_resources.py). Nothing
// of them is kept in this folder, so an edit on the iOS side is in the next Android build.
abstract class ImportAppleResources : DefaultTask() {
  @get:InputFiles
  @get:PathSensitive(PathSensitivity.RELATIVE)
  abstract val sources: ConfigurableFileCollection

  @get:InputFile
  @get:PathSensitive(PathSensitivity.NONE)
  abstract val script: RegularFileProperty

  @get:Internal
  abstract val repo: DirectoryProperty

  @get:OutputDirectory
  abstract val outputDir: DirectoryProperty

  @get:Inject
  abstract val exec: ExecOperations

  @TaskAction
  fun run() {
    exec.exec {
      commandLine(
        "python3", script.get().asFile.path,
        "--out", outputDir.get().asFile.path,
        "--repo", repo.get().asFile.path,
      )
    }
  }
}

// The iOS project: this folder's parent, or wherever -PappleRepo says — a copy of this folder made
// somewhere else to build in still reads the real one.
val appleRepo = providers.gradleProperty("appleRepo").map { layout.projectDirectory.dir(it) }
  .getOrElse(rootProject.layout.projectDirectory.dir(".."))
val importAppleResources = tasks.register<ImportAppleResources>("importAppleResources") {
  script.set(rootProject.layout.projectDirectory.file("tools/import_apple_resources.py"))
  repo.set(appleRepo)
  sources.from(
    appleRepo.dir("HexChessKit/UI/Resources/Pieces.xcassets"),
    appleRepo.dir("HexChess/Resources/Assets.xcassets"),
    appleRepo.dir("HexChessKit/UI/Resources/Sounds"),
    appleRepo.dir("HexChess/Resources/NotificationSounds"),
    appleRepo.dir("HexChess/Resources/Music"),
    appleRepo.file("HexChess/Resources/Localizable.xcstrings"),
    appleRepo.file("HexChessKit/UI/Resources/Localizable.xcstrings"),
    appleRepo.file("HexChess/Resources/InfoPlist.xcstrings"),
    appleRepo.file("HexChess/Features/Puzzles/DailyPuzzles.json"),
    appleRepo.file("HexChess/Features/Profile/Countries.json"),
  )
}

// One of those sounds over again, as a resource: a notification channel's sound has to be one, and
// can't be an asset (Services/RefillNotifier.kt). The same script writes it, on its own, so that
// compiling — which needs the resources' names — doesn't wait on every image being copied.
abstract class ImportNotificationSound : DefaultTask() {
  @get:InputFiles
  @get:PathSensitive(PathSensitivity.RELATIVE)
  abstract val sources: ConfigurableFileCollection

  @get:InputFile
  @get:PathSensitive(PathSensitivity.NONE)
  abstract val script: RegularFileProperty

  @get:Internal
  abstract val repo: DirectoryProperty

  @get:OutputDirectory
  abstract val outputDir: DirectoryProperty

  @get:Inject
  abstract val exec: ExecOperations

  @TaskAction
  fun run() {
    exec.exec {
      commandLine(
        "python3", script.get().asFile.path,
        "--res-out", outputDir.get().asFile.path,
        "--repo", repo.get().asFile.path,
      )
    }
  }
}

val importNotificationSound = tasks.register<ImportNotificationSound>("importNotificationSound") {
  script.set(rootProject.layout.projectDirectory.file("tools/import_apple_resources.py"))
  repo.set(appleRepo)
  sources.from(appleRepo.dir("HexChess/Resources/NotificationSounds"))
}

androidComponents {
  onVariants { variant ->
    variant.sources.assets?.addGeneratedSourceDirectory(importAppleResources, ImportAppleResources::outputDir)
    variant.sources.res?.addGeneratedSourceDirectory(importNotificationSound, ImportNotificationSound::outputDir)
  }
}

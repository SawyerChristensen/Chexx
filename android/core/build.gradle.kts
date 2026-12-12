plugins {
  alias(libs.plugins.kotlin.jvm)
  alias(libs.plugins.kotlin.serialization)
}

java {
  sourceCompatibility = JavaVersion.VERSION_17
  targetCompatibility = JavaVersion.VERSION_17
}

kotlin {
  compilerOptions {
    jvmTarget.set(org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17)
  }
}

dependencies {
  implementation(libs.kotlinx.coroutines.core)
  implementation(libs.kotlinx.serialization.json)
  // The server's HTTP and WebSocket (Services/Online), here so it's tested on the JVM.
  implementation(libs.okhttp)
  testImplementation(libs.junit)
  testImplementation(libs.kotlinx.coroutines.test)
}

// OnlineIntegrationTest plays against a server on this Mac, named in HEXCHESS_TEST_SERVER
// (`npm run dev` in Backend/cloudflare: http://127.0.0.1:8787/v1), and skips itself without one. With a server named the tests are run
// every time, never taken from an earlier run: what they find is the server's doing as much as the
// code's.
tasks.test {
  // The iOS project, whose fixtures the tests read where they are (PORTING.md §2).
  systemProperty("hexchess.repo", providers.gradleProperty("appleRepo").getOrElse(rootProject.projectDir.parentFile.path))
  maxHeapSize = "2g"
  val server = providers.environmentVariable("HEXCHESS_TEST_SERVER").orElse("")
  inputs.property("HEXCHESS_TEST_SERVER", server)
  outputs.upToDateWhen { server.get().isEmpty() }
  outputs.cacheIf { server.get().isEmpty() }
  doFirst {
    if (server.get().isEmpty()) environment.remove("HEXCHESS_TEST_SERVER") else environment("HEXCHESS_TEST_SERVER", server.get())
  }
}

// The small Android part of ORBY. It turns the camera's picture and the game's sound into an MP4 file.
plugins {
    id("com.android.library")
    id("org.jetbrains.kotlin.android")
}

android {
    namespace = "orby.video"
    compileSdk = 35
    buildToolsVersion = "35.0.0"
    defaultConfig { minSdk = 24 } // it only films on Android 10 or newer (every Quest), but must fit into every game
    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }
    kotlinOptions { jvmTarget = "17" }
}

dependencies { compileOnly("org.godotengine:godot:4.5.1.stable") }

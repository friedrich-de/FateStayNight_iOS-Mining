// The Android app: one application module. The layer between the app, the engine and the
// mining kit is compiled from ../app/Sources/Native and ../kit by app/src/main/cpp/CMakeLists.txt;
// the engine itself is a library built beside it (engine/Vendor/android).
pluginManagement {
    repositories {
        google()
        mavenCentral()
        gradlePluginPortal()
    }
}

dependencyResolutionManagement {
    repositoriesMode.set(RepositoriesMode.FAIL_ON_PROJECT_REPOS)
    repositories {
        google()
        mavenCentral()
    }
}

rootProject.name = "FateStayNight"
include(":app")

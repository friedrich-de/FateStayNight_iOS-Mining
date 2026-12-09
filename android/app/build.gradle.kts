plugins {
    id("com.android.application")
}

// The signing key of the published builds is not in the repository: the build
// on GitHub gets it from the repository's secrets. Without it a release build
// is signed with this machine's debug key, which installs but cannot update a
// published build.
val keystorePath: String? = System.getenv("FSN_KEYSTORE")?.takeIf { it.isNotEmpty() }

android {
    namespace = "io.github.friedrich_de.fatestaynight"
    compileSdk = 36
    ndkVersion = "27.3.13750724"

    defaultConfig {
        applicationId = "io.github.friedrich_de.fatestaynight"
        minSdk = 26
        targetSdk = 36
        // The build on GitHub passes its build number, as it does to the iPhone package
        // (FSN_BUILD_NUMBER): it is the build number and the last part of the version (0.1.N),
        // so that every published build is newer than the one before. A build that was given
        // no number is 0.1.0.
        val buildNumber = System.getenv("FSN_BUILD_NUMBER")?.takeIf { it.isNotEmpty() }
        versionCode = (buildNumber ?: "1").toInt()
        versionName = "0.1." + (buildNumber ?: "0")
        ndk {
            // Phones and tablets, and the emulator on a PC.
            abiFilters += listOf("arm64-v8a", "x86_64")
        }
        externalNativeBuild {
            cmake {
                arguments += listOf("-DANDROID_STL=c++_static", "-DANDROID_SUPPORT_FLEXIBLE_PAGE_SIZES=ON")
            }
        }
    }

    externalNativeBuild {
        cmake {
            path = file("src/main/cpp/CMakeLists.txt")
            version = "3.31.6"
        }
    }

    signingConfigs {
        if (keystorePath != null) {
            create("release") {
                storeFile = file(keystorePath)
                storePassword = System.getenv("FSN_KEYSTORE_PASSWORD")
                keyAlias = System.getenv("FSN_KEY_ALIAS")
                keyPassword = System.getenv("FSN_KEY_PASSWORD")
            }
        }
    }

    buildTypes {
        release {
            isMinifyEnabled = false
            signingConfig = signingConfigs.findByName("release") ?: signingConfigs.getByName("debug")
        }
        debug {
            // The build for testing runs the same native code as the published one (the passes
            // over the game's scenes, tools/sweep, are run with it): optimised, with symbols.
            externalNativeBuild {
                cmake {
                    arguments += "-DCMAKE_BUILD_TYPE=RelWithDebInfo"
                }
            }
        }
    }

    lint {
        // The app's own checks of what is new in Android are done by hand when the
        // target version is raised; a one-colour version of the icon would be a new drawing.
        disable += setOf("OldTargetApi", "GradleDependency", "AndroidGradlePluginVersion", "MonochromeLauncherIcon")
        warningsAsErrors = true
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }
}

// Files of the repository that go into the package as they are, from the folders the
// Apple app takes them from, so that they are never kept twice in git.
abstract class CopyIntoAssets : DefaultTask() {
    @get:InputFiles
    @get:PathSensitive(PathSensitivity.RELATIVE)
    abstract val files: ConfigurableFileCollection

    /** The folder inside the package's assets, "" for the top. */
    @get:Input
    abstract val into: Property<String>

    @get:OutputDirectory
    abstract val assets: DirectoryProperty

    @get:Inject
    abstract val fs: FileSystemOperations

    @TaskAction
    fun copy() {
        val folder = into.get()
        fs.sync {
            from(files)
            into(if (folder.isEmpty()) assets.get().asFile else assets.get().dir(folder).asFile)
        }
    }
}

androidComponents {
    onVariants { variant ->
        val named = variant.name.replaceFirstChar { it.uppercase() }
        // The mining kit's files (docs/MINING.md), whole: the rules for undoing inflections, the
        // page of the dictionary popup, and the licences and notes that belong to them.
        val mining = tasks.register<CopyIntoAssets>("copy${named}MiningFiles") {
            files.from(rootProject.file("../kit/resources/mining"))
            into.set("mining")
        }
        variant.sources.assets?.addGeneratedSourceDirectory(mining, CopyIntoAssets::assets)
        // The scripts the app runs beside the game's own (hook/): the app copies them out of
        // the package at every start of the game and names them to the engine.
        val hooks = tasks.register<CopyIntoAssets>("copy${named}HookScripts") {
            files.from(rootProject.fileTree("../hook") { include("*.tjs") })
            into.set("hook")
        }
        variant.sources.assets?.addGeneratedSourceDirectory(hooks, CopyIntoAssets::assets)
        // The notices of the libraries inside the engine and the app, the file the Apple app carries too.
        val notices = tasks.register<CopyIntoAssets>("copy${named}Notices") {
            files.from(rootProject.file("../app/Resources/ThirdPartyNotices.txt"))
            into.set("")
        }
        variant.sources.assets?.addGeneratedSourceDirectory(notices, CopyIntoAssets::assets)
        // The licences of what the engine is built from, gathered by engine/build.sh android,
        // as the folder "licenses" (the Apple app carries the same folder).
        val licences = tasks.register<CopyIntoAssets>("copy${named}EngineLicences") {
            files.from(rootProject.fileTree("../engine/Vendor/licenses") { include("*.txt") })
            into.set("licenses")
        }
        variant.sources.assets?.addGeneratedSourceDirectory(licences, CopyIntoAssets::assets)
    }
}

plugins {
    alias(libs.plugins.android.application)
    alias(libs.plugins.kotlin.compose)
    alias(libs.plugins.kotlin.serialization)
}

/** The prayers, recordings, images and fonts both apps share, laid out as this app's assets. */
abstract class SharedAssets : DefaultTask() {
    @get:InputFiles
    @get:PathSensitive(PathSensitivity.RELATIVE)
    abstract val sources: ConfigurableFileCollection

    @get:Internal
    abstract val repository: DirectoryProperty

    @get:OutputDirectory
    abstract val output: DirectoryProperty

    @get:Inject
    abstract val files: FileSystemOperations

    @TaskAction
    fun lay() {
        val root = repository.get()
        files.sync {
            into(output)
            from(root.dir("shared/content")) { into("content") }
            from(root.dir("shared/fonts")) {
                into("fonts")
                include("*.ttf")
            }
            from(root.dir("shared/audio")) { into("audio") }
            from(root.dir("shared/mysteries")) {
                into("mysteries")
                include("**/*.jpg")
            }
            from(root.dir("shared/textures")) { into("textures") }
        }
    }
}

android {
    namespace = "app.sanctamaria"
    compileSdk {
        version = release(37) { minorApiLevel = 1 }
    }

    defaultConfig {
        applicationId = "app.sanctamaria"
        minSdk = 26
        targetSdk = 37
        versionCode = providers.gradleProperty("rosarium.build").orNull?.toInt() ?: 100
        versionName = providers.gradleProperty("rosarium.version").orNull ?: "2.0.0"
        testInstrumentationRunner = "androidx.test.runner.AndroidJUnitRunner"
    }

    buildFeatures {
        compose = true
        buildConfig = true
    }

    // The key that proves to Google Play who uploads. Without it, the release build stays unsigned.
    val uploadStore = providers.environmentVariable("ROSARIUM_UPLOAD_STORE").orNull
    if (uploadStore != null) {
        signingConfigs.create("upload") {
            storeFile = file(uploadStore)
            storePassword = providers.environmentVariable("ROSARIUM_UPLOAD_PASSWORD").get()
            keyAlias = providers.environmentVariable("ROSARIUM_UPLOAD_KEY").get()
            keyPassword = storePassword
        }
    }

    buildTypes {
        release {
            signingConfig = signingConfigs.findByName("upload")
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"), "proguard-rules.pro")
        }
    }

    androidResources {
        generateLocaleConfig = true
        localeFilters += listOf("es", "en")
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    lint {
        warningsAsErrors = true
        abortOnError = true
        // Versions are raised on purpose, not whenever a newer one appears.
        disable += listOf("GradleDependency", "AndroidGradlePluginVersion", "NewerVersionAvailable", "OldTargetApi")
        // The copy is shared with the iPhone, which uses strings this app does not.
        disable += "UnusedResources"
        // It takes Spanish words for misspelled English.
        disable += "Typos"
    }
}

kotlin {
    compilerOptions {
        allWarningsAsErrors = true
    }
}

androidComponents {
    onVariants { variant ->
        val shared = rootProject.layout.projectDirectory.dir("..")
        val task = tasks.register<SharedAssets>("share${variant.name.replaceFirstChar(Char::uppercase)}Assets") {
            repository = shared
            sources.from(
                shared.dir("shared/content"),
                shared.dir("shared/fonts"),
                shared.dir("shared/audio"),
                shared.dir("shared/mysteries"),
                shared.dir("shared/textures"),
            )
        }
        variant.sources.assets?.addGeneratedSourceDirectory(task, SharedAssets::output)
    }
}

dependencies {
    implementation(project(":core"))
    implementation(platform(libs.compose.bom))
    implementation(libs.activity.compose)
    implementation(libs.compose.foundation)
    implementation(libs.compose.material3)
    implementation(libs.compose.navigation.suite)
    implementation(libs.core.ktx)
    implementation(libs.glance.appwidget)
    implementation(libs.lifecycle.runtime.compose)
    implementation(libs.media3.exoplayer)
    implementation(libs.media3.session)
    implementation(libs.navigation3.runtime)
    implementation(libs.navigation3.ui)
    implementation(libs.serialization.json)
    implementation(libs.splashscreen)
    // The system's SQLite deletes a file it finds damaged; this one leaves the journal alone.
    implementation(libs.sqlite.bundled)

    androidTestImplementation(platform(libs.compose.bom))
    androidTestImplementation(libs.compose.ui.test)
    androidTestImplementation(libs.compose.ui.test.accessibility)
    debugImplementation(libs.compose.ui.test.manifest)
}

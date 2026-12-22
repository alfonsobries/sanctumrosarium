import org.jetbrains.kotlin.gradle.dsl.JvmTarget

plugins {
    alias(libs.plugins.kotlin.jvm)
    alias(libs.plugins.kotlin.serialization)
}

java {
    sourceCompatibility = JavaVersion.VERSION_17
    targetCompatibility = JavaVersion.VERSION_17
}

kotlin {
    explicitApi()
    compilerOptions {
        jvmTarget = JvmTarget.JVM_17
        allWarningsAsErrors = true
    }
}

dependencies {
    api(libs.sqlite)
    implementation(libs.serialization.json)
    testImplementation(libs.junit.jupiter)
    testImplementation(libs.sqlite.bundled)
    testRuntimeOnly(libs.junit.launcher)
}

val repository = rootDir.parentFile

tasks.test {
    useJUnitPlatform()
    systemProperty("repository", repository.path)
    inputs.dir(repository.resolve("shared"))
    inputs.files(fileTree(repository.resolve("app/assets/audio")) { include("*/manifest.json") })
}

allprojects {
    repositories {
        google()
        mavenCentral()
    }
}

val newBuildDir: Directory = rootProject.layout.buildDirectory.dir("../../build").get()
rootProject.layout.buildDirectory.value(newBuildDir)

subprojects {
    val newSubprojectBuildDir: Directory = newBuildDir.dir(project.name)
    project.layout.buildDirectory.value(newSubprojectBuildDir)
}
subprojects {
    project.evaluationDependsOn(":app")
}

// Some plugins (e.g. webcrypto 0.5.8) ship an android/build.gradle pinned to an
// old compileSdk that AndroidX libraries newer than it now refuse to compile
// against ("requires ... to compile against version 34 or later" from
// checkReleaseAarMetadata). The app itself already compiles against a current
// SDK (set directly in app/build.gradle.kts, so :app is excluded here); forcing
// every other plugin subproject to match it fixes the metadata check without
// waiting on each plugin to bump its own pin.
//
// :app must be excluded rather than just left redundant: the evaluationDependsOn(":app")
// above forces :app to fully evaluate as soon as any other subproject is configured,
// so by the time this block's own pass over :app would run, :app is already evaluated
// and afterEvaluate on it throws "already evaluated".
//
// The same pass gives every plugin :app's NDK. A plugin that compiles C itself
// (webcrypto 0.5.8 builds BoringSSL with CMake and pins no NDK) otherwise gets
// AGP 8.13's default r27, which links for 4 KB pages, and Play refuses any
// update carrying a library like that. See docs/android-release.md, "16 KB pages".
subprojects {
    if (path != ":app") {
        afterEvaluate {
            val appNdk = project(":app").extensions.getByType(com.android.build.gradle.BaseExtension::class.java).ndkVersion
            extensions.findByType(com.android.build.gradle.BaseExtension::class.java)?.let {
                it.compileSdkVersion(36)
                if (appNdk != null) it.ndkVersion = appNdk
            }
        }
    }
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}

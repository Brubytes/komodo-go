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
// AGP 9 checks AAR metadata for library modules too. Some plugins still
// declare an old compileSdk (e.g. irondash_engine_context: 31) while their
// AndroidX dependencies need 34+, so compile plugin libraries against at least
// the app's SDK. The plugin's minSdk/targetSdk are unaffected.
subprojects {
    afterEvaluate {
        extensions.findByType<com.android.build.gradle.LibraryExtension>()?.apply {
            val minCompileSdk = 36
            if ((compileSdk ?: 0) < minCompileSdk) {
                compileSdk = minCompileSdk
            }
        }
    }
}
subprojects {
    project.evaluationDependsOn(":app")
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}

allprojects {
    repositories {
        google()
        mavenCentral()
        // Admin app: the live-streaming library (RootEncoder) is published on JitPack only.
        maven {
            url = uri("https://jitpack.io")
            content { includeGroupByRegex("com\\.github\\.pedroSG94.*") }
        }
    }
}

val newBuildDir: Directory =
    rootProject.layout.buildDirectory
        .dir("../../build")
        .get()
rootProject.layout.buildDirectory.value(newBuildDir)

subprojects {
    val newSubprojectBuildDir: Directory = newBuildDir.dir(project.name)
    project.layout.buildDirectory.value(newSubprojectBuildDir)
}
subprojects {
    project.evaluationDependsOn(":app")
}

// Android lint crashes on the webview plugin's generated Kotlin (a lint bug,
// not a problem in our code), so skip the release lint check. Dart code is
// still checked by `flutter analyze` in CI.
allprojects {
    tasks.matching { it.name.startsWith("lintVital") }.configureEach { enabled = false }
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}

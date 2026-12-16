allprojects {
    repositories {
        google()
        mavenCentral()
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

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}

// The Jitsi plugin is published compiled against android-34, but its own
// androidx.media3 dependency requires 35 or newer. Lift every library module to
// the same compileSdk the app uses, which is what the AAR metadata check wants.
subprojects {
    plugins.withId("com.android.library") {
        afterEvaluate {
            val android = extensions.findByName("android") ?: return@afterEvaluate
            val setter = android.javaClass.methods.firstOrNull {
                it.name == "setCompileSdk" && it.parameterTypes.size == 1
            } ?: return@afterEvaluate
            try {
                setter.invoke(android, 36)
            } catch (_: Exception) {
                // Leave the module as it is; the app module is what ships.
            }
        }
    }
}

// Android lint crashes on this plugin set under the runner's JDK
// (NoSuchMethodError inside lint's own Kotlin parser). It is not part of the
// deliverable, so release lint is switched off for every Android module.
subprojects {
    plugins.withId("com.android.library") {
        afterEvaluate {
            val android = extensions.findByName("android") ?: return@afterEvaluate
            try {
                android.withGroovyBuilder {
                    "lint" { "checkReleaseBuilds"(false) }
                }
            } catch (_: Exception) {
            }
        }
    }
}

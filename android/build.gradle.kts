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

    // Plugins such as whisper_ggml may pin a newer NDK than this Flutter app.
    // Use the app's NDK version so one installed NDK builds all modules.
    val useAppNdk: () -> Unit = {
        if (project.name != "app") {
            val pluginAndroid = project.extensions.findByName("android")
            val appAndroid = rootProject.project(":app").extensions.findByName("android")
            if (pluginAndroid != null && appAndroid != null) {
                try {
                    val getter = appAndroid.javaClass.methods.firstOrNull {
                        it.name == "getNdkVersion" && it.parameterCount == 0
                    }
                    val ndk = getter?.invoke(appAndroid) as? String
                    if (ndk != null) {
                        val setter = pluginAndroid.javaClass.methods.firstOrNull {
                            it.name == "setNdkVersion" && it.parameterCount == 1
                        }
                        setter?.invoke(pluginAndroid, ndk)
                    }
                } catch (_: Throwable) {
                    // Let Gradle report its normal NDK error if the override fails.
                }
            }
        }
    }
    if (project.state.executed) {
        useAppNdk()
    } else {
        project.afterEvaluate { useAppNdk() }
    }
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}

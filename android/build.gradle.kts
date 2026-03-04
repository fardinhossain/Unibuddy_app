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

// Align Java/Kotlin toolchains across all modules to avoid Java 8 warnings
// Note: Do not force JavaCompile options like `options.release` globally,
// as it breaks Android plugin modules. Configure only within app module.

// Suppress obsolete option warnings from transitive plugins using -source/-target 8
subprojects {
    tasks.withType(org.gradle.api.tasks.compile.JavaCompile::class).configureEach {
        options.compilerArgs.add("-Xlint:-options")
    }
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}

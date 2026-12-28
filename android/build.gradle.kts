allprojects {
    repositories {
        google()
        maven(url = "https://maven-central.storage-download.googleapis.com/maven2/")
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

subprojects {
    if (name != "app") {
        tasks.withType(org.jetbrains.kotlin.gradle.tasks.KotlinCompile::class.java).configureEach {
            val compileTaskName = name
            compilerOptions.jvmTarget.set(
                project.provider {
                    val javaTaskName = compileTaskName.replace("Kotlin", "JavaWithJavac")
                    val javaTask =
                        project.tasks.findByName(javaTaskName) as? JavaCompile
                            ?: project.tasks.withType(JavaCompile::class.java).firstOrNull()
                    val raw = javaTask?.targetCompatibility ?: "17"
                    val normalized = if (raw == "8") "1.8" else raw
                    org.jetbrains.kotlin.gradle.dsl.JvmTarget.fromTarget(normalized)
                },
            )
        }
    }
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}

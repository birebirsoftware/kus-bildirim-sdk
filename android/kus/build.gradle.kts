plugins {
    alias(libs.plugins.android.library)
    `maven-publish`
    signing
}

group = "com.birebirsoft.kus"
version = providers.gradleProperty("kusVersion").get()

android {
    namespace = "com.birebirsoft.kus"
    compileSdk = 36

    defaultConfig {
        minSdk = 23
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    lint {
        warningsAsErrors = true
        lintConfig = file("lint.xml")
    }

    publishing {
        singleVariant("release") {
            withSourcesJar()
            withJavadocJar()
        }
    }

    testOptions {
        // RegistrationFlowTest gerçek Core'u çalıştırır: Android sınıfları hata fırlatmak yerine boş değer döner
        unitTests.isReturnDefaultValues = true
        unitTests.all {
            // Sözleşme testi: protocol/contract.json. Dosya girdi sayılır; değişince test yeniden çalışır.
            val contract = rootDir.resolve("../protocol/contract.json")
            it.inputs.file(contract)
            it.systemProperty("kus.contract", contract.canonicalPath)
        }
    }
}

dependencies {
    // api: uygulamanın kendi FirebaseMessagingService'i Kus.handleMessage(RemoteMessage) çağırır
    api(libs.firebase.messaging)
    implementation(libs.androidx.core)
    testImplementation(libs.junit)
    testImplementation(libs.json)
}

// Maven Central: `publishReleasePublicationToStagingRepository` imzalı dosyaları build/staging'e yazar; release iş akışı
// bunu Central Portal'a yükler. İmza anahtarı yoksa (yerelde) imzasız yazılır.
publishing {
    publications {
        register<MavenPublication>("release") {
            artifactId = "kus-android"
            afterEvaluate { from(components["release"]) }
            pom {
                name = "Kuş Bildirim Android SDK"
                description = "Kuş Bildirim push bildirim SDK'sı"
                url = "https://github.com/birebirsoftware/kus-bildirim-sdk"
                licenses {
                    license {
                        name = "Apache-2.0"
                        url = "https://www.apache.org/licenses/LICENSE-2.0.txt"
                    }
                }
                developers {
                    developer {
                        id = "birebirsoft"
                        name = "Birebirsoft"
                        url = "https://github.com/birebirsoftware"
                    }
                }
                scm {
                    url = "https://github.com/birebirsoftware/kus-bildirim-sdk"
                    connection = "scm:git:https://github.com/birebirsoftware/kus-bildirim-sdk.git"
                }
            }
        }
    }
    repositories {
        maven {
            name = "staging"
            url = uri(layout.buildDirectory.dir("staging"))
        }
    }
}

signing {
    val key = providers.environmentVariable("SIGNING_KEY").orNull
    if (key != null) {
        useInMemoryPgpKeys(key, providers.environmentVariable("SIGNING_PASSWORD").orNull.orEmpty())
        sign(publishing.publications)
    }
}

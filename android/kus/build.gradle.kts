plugins {
    alias(libs.plugins.android.library)
}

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

    testOptions {
        unitTests.all {
            // Sözleşme testi: protocol/contract.json. Dosya girdi sayılır; değişince test yeniden çalışır.
            val contract = rootDir.resolve("../protocol/contract.json")
            it.inputs.file(contract)
            it.systemProperty("kus.contract", contract.canonicalPath)
        }
    }
}

dependencies {
    testImplementation(libs.junit)
    testImplementation(libs.json)
}

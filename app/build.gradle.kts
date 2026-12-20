import java.io.ByteArrayOutputStream
import java.io.FileInputStream
import java.util.Properties

plugins {
    alias(libs.plugins.android.application)
    alias(libs.plugins.kotlin.compose)
    alias(libs.plugins.ksp)
}

val keystorePropertiesFile = rootProject.file("app/keystore/keystore.properties")
val keystoreProperties = Properties()
if (keystorePropertiesFile.exists()) {
    keystoreProperties.load(FileInputStream(keystorePropertiesFile))
}

android {
    namespace = "me.ayra.music"
    compileSdk {
        version =
            release(36) {
                minorApiLevel = 1
            }
    }

    defaultConfig {
        applicationId = "me.ayra.music.widget"
        minSdk = 24
        targetSdk = 37
        versionCode = 4
        versionName = "1.3.0-widget"

        testInstrumentationRunner = "androidx.test.runner.AndroidJUnitRunner"
        buildConfigField("boolean", "IS_VGM_BUILD", "false")
        buildConfigField("boolean", "IS_YTM_BUILD", "false")
    }

    signingConfigs {
        create("release") {
            if (!keystoreProperties.isEmpty) {
                storeFile = file(keystoreProperties["storeFile"] as String)
                storePassword = keystoreProperties["storePassword"] as String
                keyAlias = keystoreProperties["keyAlias"] as String
                keyPassword = keystoreProperties["keyPassword"] as String
            }
        }
    }

    buildTypes {
        debug {
            buildConfigField("boolean", "IS_VGM_BUILD", "false")
            buildConfigField("boolean", "IS_YTM_BUILD", "false")
            signingConfig = if (keystorePropertiesFile.exists()) signingConfigs["release"] else signingConfigs["debug"]
        }
        release {
            isMinifyEnabled = true
            isShrinkResources = false
            buildConfigField("boolean", "IS_VGM_BUILD", "false")
            buildConfigField("boolean", "IS_YTM_BUILD", "false")
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro",
            )
            signingConfig = if (keystorePropertiesFile.exists()) signingConfigs["release"] else signingConfigs["debug"]
        }
        create("debugVGM") {
            initWith(getByName("debug"))
            matchingFallbacks += listOf("debug")
            // applicationIdSuffix = ".vgm.debug"
            versionNameSuffix = "-vgm-debug"
            isDebuggable = true
            buildConfigField("boolean", "IS_VGM_BUILD", "true")
            buildConfigField("boolean", "IS_YTM_BUILD", "false")
            signingConfig = if (keystorePropertiesFile.exists()) signingConfigs["release"] else signingConfigs["debug"]
        }
        create("releaseVGM") {
            initWith(getByName("release"))
            matchingFallbacks += listOf("release")
            isMinifyEnabled = true
            isShrinkResources = false
            // applicationIdSuffix = ".vgm"
            versionNameSuffix = "-vgm"
            buildConfigField("boolean", "IS_VGM_BUILD", "true")
            buildConfigField("boolean", "IS_YTM_BUILD", "false")
            signingConfig = if (keystorePropertiesFile.exists()) signingConfigs["release"] else signingConfigs["debug"]
        }
        create("debugYTM") {
            initWith(getByName("debug"))
            matchingFallbacks += listOf("debug")
            versionNameSuffix = "-ytm-debug"
            isDebuggable = true
            buildConfigField("boolean", "IS_VGM_BUILD", "false")
            buildConfigField("boolean", "IS_YTM_BUILD", "true")
            signingConfig = if (keystorePropertiesFile.exists()) signingConfigs["release"] else signingConfigs["debug"]
        }
        create("releaseYTM") {
            initWith(getByName("release"))
            matchingFallbacks += listOf("release")
            isMinifyEnabled = true
            isShrinkResources = false
            versionNameSuffix = "-ytm"
            buildConfigField("boolean", "IS_VGM_BUILD", "false")
            buildConfigField("boolean", "IS_YTM_BUILD", "true")
            signingConfig = if (keystorePropertiesFile.exists()) signingConfigs["release"] else signingConfigs["debug"]
        }
        create("debugVGMYTM") {
            initWith(getByName("debugVGM"))
            matchingFallbacks += listOf("debugVGM", "debug")
            versionNameSuffix = "-vgm-ytm-debug"
            isDebuggable = true
            buildConfigField("boolean", "IS_VGM_BUILD", "true")
            buildConfigField("boolean", "IS_YTM_BUILD", "true")
            signingConfig = if (keystorePropertiesFile.exists()) signingConfigs["release"] else signingConfigs["debug"]
        }
        create("releaseVGMYTM") {
            initWith(getByName("releaseVGM"))
            matchingFallbacks += listOf("releaseVGM", "release")
            isMinifyEnabled = true
            isShrinkResources = false
            versionNameSuffix = "-vgm-ytm"
            buildConfigField("boolean", "IS_VGM_BUILD", "true")
            buildConfigField("boolean", "IS_YTM_BUILD", "true")
            signingConfig = if (keystorePropertiesFile.exists()) signingConfigs["release"] else signingConfigs["debug"]
        }
    }
    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_11
        targetCompatibility = JavaVersion.VERSION_11

        isCoreLibraryDesugaringEnabled = true
    }
    buildFeatures {
        compose = true
        buildConfig = true
    }
    sourceSets {
        listOf("debugYTM", "releaseYTM", "debugVGMYTM", "releaseVGMYTM").forEach { sourceSetName ->
            getByName(sourceSetName) {
                java.srcDir("src/ytm/java")
                res.srcDir("src/ytm/res")
            }
        }
        listOf("debugVGM", "releaseVGM", "debugVGMYTM", "releaseVGMYTM").forEach { sourceSetName ->
            getByName(sourceSetName) {
                manifest.srcFile("src/vgm/AndroidManifest.xml")
            }
        }
        listOf("debug", "release", "debugVGM", "releaseVGM").forEach { sourceSetName ->
            getByName(sourceSetName) {
                java.srcDir("src/nonYtm/java")
            }
        }
    }
}

dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.5")

    implementation(libs.androidx.core.ktx)
    implementation(libs.androidx.lifecycle.runtime.ktx)
    implementation(libs.androidx.activity.compose)
    implementation(platform(libs.androidx.compose.bom))
    implementation(libs.androidx.compose.ui)
    implementation(libs.androidx.compose.ui.graphics)
    implementation(libs.androidx.compose.ui.tooling.preview)
    implementation(libs.androidx.compose.material3)
    implementation(libs.androidx.compose.material3.adaptive.navigation.suite)
    implementation(libs.androidx.compose.material.icons.extended)
    implementation(libs.androidx.lifecycle.viewmodel.compose)
    implementation(libs.androidx.navigation.compose)
    implementation(libs.androidx.media3.exoplayer)
    implementation(libs.androidx.media3.datasource)
    implementation(libs.androidx.media3.session)
    implementation(libs.coil.compose)
    implementation(libs.coil.network.ktor3)
    implementation(libs.google.material)
    implementation(libs.androidx.palette.ktx)
    implementation(libs.androidx.room.runtime)
    implementation(libs.androidx.room.ktx)
    implementation(libs.reorderable)
    implementation(libs.ktor.client.core)
    implementation(libs.ktor.client.android)
    implementation(libs.ktor.client.content.negotiation)
    implementation(libs.ktor.serialization.kotlinx.json)
    implementation(libs.haze)
    implementation(libs.okhttp)
    implementation(libs.pipepipe.extractor)
    implementation(libs.android.taglib)
    ksp(libs.androidx.room.compiler)
    testImplementation(libs.junit)
    androidTestImplementation(libs.androidx.junit)
    androidTestImplementation(libs.androidx.espresso.core)
    androidTestImplementation(platform(libs.androidx.compose.bom))
    androidTestImplementation(libs.androidx.compose.ui.test.junit4)
    debugImplementation(libs.androidx.compose.ui.tooling)
    debugImplementation(libs.androidx.compose.ui.test.manifest)
}

configurations.all {
    exclude(group = "com.google.protobuf", module = "protobuf-java")
}

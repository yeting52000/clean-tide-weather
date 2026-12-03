plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "com.sunny.clean_tide"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.sunny.clean_tide"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName

        // 只保留手机常用的两种 ABI：ONNX Runtime 自带 4 种架构的 .so，
        // 不裁的话包会白涨一倍多。
        ndk {
            abiFilters += listOf("arm64-v8a", "armeabi-v7a")
        }

        // 2026-11-19：MNN 抠图引擎（替代 ORT）。JNI 桥接层用 CMake 编译，
        // 链接 jniLibs 里的 libMNN.so（腾讯国产引擎，专为 arm64 优化）。
        externalNativeBuild {
            cmake {
                cppFlags += "-std=c++17"
                arguments += "-DANDROID_SUPPORT_FLEXIBLE_PAGE_SIZES=ON" // 16KB 页兼容
                // 只编 JNI 桥接需要的 ABI（MNN so 只放了这两种），别去碰 x86/x86_64。
                abiFilters += listOf("arm64-v8a", "armeabi-v7a")
            }
        }
    }

    externalNativeBuild {
        cmake {
            path = file("src/main/cpp/CMakeLists.txt")
            version = "3.31.0" // NDK 28 需要新版 CMake（3.22 不认其 clang++）
        }
    }

    androidResources {
        // 模型已是压缩过的，再让 aapt 压一次既慢又没收益。
        noCompress += "onnx"
        noCompress += "mnn"
    }

    buildTypes {
        release {
            // TODO: Add your own signing config for the release build.
            // Signing with the debug keys for now, so `flutter run --release` works.
            signingConfig = signingConfigs.getByName("debug")
            // 混淆规则不用手动配：Flutter 插件会自动追加 app/proguard-rules.pro
            // （v1.1.45 已把 MnnBridge 的 keep 规则写进该文件）。
        }
    }

    // 自用包跳过 release 静态检查：AGP 的 lintVital 依赖的 Kotlin 编译器
    // 在 Gradle 缓存里偶发缺失，会中断出包；Flutter 代码本身不依赖它。
    lint {
        checkReleaseBuilds = false
        abortOnError = false
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

dependencies {
    // 端上抠图：2026-11-19 从 ONNX Runtime 换成腾讯 MNN。
    // ORT 在这台荣耀 arm64 真机上 s.run() 卡死（桌面正常、换版本/线程/架构都无效），
    // MNN 纯 C++ 无第三方依赖、专为国产机优化，so 已放 jniLibs，JNI 桥接用 CMake 编译。
    // 纯本地推理，不联网、不依赖谷歌服务。
}

flutter {
    source = "../.."
}

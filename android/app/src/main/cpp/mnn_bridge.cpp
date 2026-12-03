/*
 * MNN 抠图推理桥接（JNI）
 * ---------------------------------------------------------------------------
 * 为什么换 MNN：ORT 1.31/1.19 在这台荣耀 arm64 真机上 s.run() 卡死（桌面 x86 正常），
 * MNN 是腾讯专为国产手机优化的引擎（纯 C++、无第三方依赖、手写 ARM 汇编），
 * 从 native 实现上彻底绕开 ORT 的卡死问题。
 *
 * 只暴露一个方法给 Kotlin：
 *   nativeInfer(modelPath, float[3*320*320]) -> float[320*320]
 * 输入的 3*320*320 是已经做好的 NCHW + 归一化数据（Kotlin 侧算），
 * 本文件负责：填张量 -> run -> 取第 0 个输出 -> min/max 归一化 -> 返回。
 *
 * 全部严格照搬桌面已验证跑通的 verify.py（同模型、单线程、NCHW、输出 1959）。
 * session 进程级缓存：模型只加载一次，多次推理复用。
 */
#include <jni.h>
#include <vector>
#include <mutex>
#include <math.h>
#include <cmath>
#include <android/log.h>
#include <MNN/Interpreter.hpp>
#include <MNN/Tensor.hpp>

#define LOG_TAG "MnnBridge"
#define LOGI(...) __android_log_print(ANDROID_LOG_INFO, LOG_TAG, __VA_ARGS__)
#define LOGE(...) __android_log_print(ANDROID_LOG_ERROR, LOG_TAG, __VA_ARGS__)

static const int SIZE = 320;

// 进程级单例：Interpreter / Session 只创建一次，全局复用（避免每次重新加载 4.6MB 模型）。
class ModelHolder {
public:
    static ModelHolder& instance() {
        static ModelHolder h;
        return h;
    }

    bool ensure(const char* modelPath) {
        std::lock_guard<std::mutex> lk(lock);
        if (interpreter != nullptr && session != nullptr) return true;
        LOGI("loading model: %s", modelPath);
        interpreter = MNN::Interpreter::createFromFile(modelPath);
        if (interpreter == nullptr) {
            LOGE("createFromFile FAILED");
            return false;
        }
        MNN::ScheduleConfig cfg;
        cfg.type = MNN_FORWARD_CPU;
        cfg.numThread = 1;  // 单线程：避开大小核调度死锁（桌面 verify.py 也是 1）
        session = interpreter->createSession(cfg);
        if (session == nullptr) {
            LOGE("createSession FAILED");
            return false;
        }
        LOGI("model ready");
        return true;
    }

    // 输入 rgbNchw 长度 3*SIZE*SIZE（已归一化 NCHW）；输出长度 SIZE*SIZE 概率图。
    // 失败返回空 vector。
    std::vector<float> infer(const float* rgbNchw) {
        std::lock_guard<std::mutex> lk(lock);
        if (interpreter == nullptr || session == nullptr) return std::vector<float>();

        MNN::Tensor* inTensor = interpreter->getSessionInput(session, nullptr);
        if (inTensor == nullptr) {
            LOGE("getSessionInput FAILED");
            return std::vector<float>();
        }
        // 从 session 输入张量创建同 shape 的 host 张量（NCHW），填数据后 copy 进去。
        MNN::Tensor inHost(inTensor, MNN::Tensor::CAFFE);
        float* dst = inHost.host<float>();
        if (dst == nullptr) {
            LOGE("input host nullptr");
            return std::vector<float>();
        }
        for (int i = 0; i < 3 * SIZE * SIZE; ++i) dst[i] = rgbNchw[i];
        inTensor->copyFromHostTensor(&inHost);

        MNN::ErrorCode ret = interpreter->runSession(session);
        if (ret != MNN::NO_ERROR) {
            LOGE("runSession FAILED: %d", (int)ret);
            return std::vector<float>();
        }

        // 取第 0 个输出（转换时它是 "1959"，最终 mask），桌面 verify.py 验证过。
        MNN::Tensor* outTensor = interpreter->getSessionOutput(session, "1959");
        if (outTensor == nullptr) {
            LOGE("getSessionOutput 1959 FAILED");
            return std::vector<float>();
        }
        MNN::Tensor outHost(outTensor, MNN::Tensor::CAFFE);
        // 关键（v1.1.46 修 NaN）：Tensor(dst, type) 构造只拷形状不拷数据！
        // 桌面 Python 验证时 API 自动做了 device->host 拷贝，手写 C++ 漏了这步，
        // 读到的是未初始化内存 → 出现 NaN → Kotlin round(NaN) 报「Cannot round NaN value」。
        if (!outTensor->copyToHostTensor(&outHost)) {
            LOGE("copyToHostTensor FAILED");
            return std::vector<float>();
        }
        const float* src = outHost.host<float>();
        if (src == nullptr) {
            LOGE("output host nullptr");
            return std::vector<float>();
        }

        const int n = SIZE * SIZE;
        std::vector<float> flat(n);
        float mn = INFINITY, mx = -INFINITY;
        for (int i = 0; i < n; ++i) {
            float v = src[i];
            if (!std::isfinite(v)) continue; // NaN/Inf 防御：不进 min/max，也不进输出
            flat[i] = v;
            if (v < mn) mn = v;
            if (v > mx) mx = v;
        }
        if (!std::isfinite(mn) || !std::isfinite(mx)) {
            LOGE("output all NaN/Inf");
            return std::vector<float>();
        }
        // rembg 做法：(x - min) / (max - min)，增强对比。
        float span = (mx - mn > 1e-6f) ? (mx - mn) : 1.0f;
        for (int i = 0; i < n; ++i) {
            float& v = flat[i];
            v = std::isfinite(v) ? (v - mn) / span : 0.0f;
        }
        LOGI("infer OK, min=%f max=%f", mn, mx);
        return flat;
    }

private:
    ModelHolder() : interpreter(nullptr), session(nullptr) {}
    std::mutex lock;
    MNN::Interpreter* interpreter;
    MNN::Session* session;
};

extern "C" {

// 前向声明：JNI_OnLoad 里注册要用到下面的两个实现。
JNIEXPORT jboolean JNICALL Java_com_sunny_clean_tide_MnnBridge_nativeLoad(JNIEnv*, jobject, jstring);
JNIEXPORT jfloatArray JNICALL Java_com_sunny_clean_tide_MnnBridge_nativeInfer(JNIEnv*, jobject, jfloatArray);

// 2026-11-19 v1.1.45 加固：v1.1.44 在荣耀真机上报「No implementation found for nativeLoad」，
// 但包内 so 符号齐全、类名正确——按名字查找这条路在某些 ROM 上不可靠。
// 改成 JNI_OnLoad + RegisterNatives 显式注册：库一加载就绑定方法，彻底绕开名字查找。
// 若绑定失败，loadLibrary 会直接抛出真实错误（不再误导排查方向）。
jint JNI_OnLoad(JavaVM* vm, void* /*reserved*/) {
    JNIEnv* env = nullptr;
    if (vm->GetEnv((void**)&env, JNI_VERSION_1_6) != JNI_OK) {
        LOGE("JNI_OnLoad: GetEnv FAILED");
        return JNI_ERR;
    }
    jclass cls = env->FindClass("com/sunny/clean_tide/MnnBridge");
    if (cls == nullptr) {
        LOGE("JNI_OnLoad: FindClass MnnBridge FAILED");
        return JNI_ERR;
    }
    JNINativeMethod methods[] = {
        {"nativeLoad",  "(Ljava/lang/String;)Z", (void*)Java_com_sunny_clean_tide_MnnBridge_nativeLoad},
        {"nativeInfer", "([F)[F",                (void*)Java_com_sunny_clean_tide_MnnBridge_nativeInfer},
    };
    if (env->RegisterNatives(cls, methods, sizeof(methods) / sizeof(JNINativeMethod)) != JNI_OK) {
        LOGE("JNI_OnLoad: RegisterNatives FAILED");
        return JNI_ERR;
    }
    LOGI("JNI_OnLoad: natives registered OK");
    return JNI_VERSION_1_6;
}

JNIEXPORT jboolean JNICALL
Java_com_sunny_clean_tide_MnnBridge_nativeLoad(JNIEnv* env, jobject thiz, jstring modelPath) {
    const char* p = env->GetStringUTFChars(modelPath, nullptr);
    bool ok = ModelHolder::instance().ensure(p);
    env->ReleaseStringUTFChars(modelPath, p);
    return ok ? JNI_TRUE : JNI_FALSE;
}

JNIEXPORT jfloatArray JNICALL
Java_com_sunny_clean_tide_MnnBridge_nativeInfer(JNIEnv* env, jobject thiz, jfloatArray input) {
    jsize len = env->GetArrayLength(input);
    if (len != 3 * SIZE * SIZE) {
        LOGE("input len wrong: %d", (int)len);
        return env->NewFloatArray(0);
    }
    jfloat* in = env->GetFloatArrayElements(input, nullptr);
    std::vector<float> out = ModelHolder::instance().infer(in);
    env->ReleaseFloatArrayElements(input, in, JNI_ABORT);

    if (out.empty()) return env->NewFloatArray(0);
    jfloatArray result = env->NewFloatArray((jsize)out.size());
    env->SetFloatArrayRegion(result, 0, (jsize)out.size(), out.data());
    return result;
}

} // extern "C"

// The C functions Dart calls on Android (lib/src/dn_calendar_bindings.dart
// opens libdn_calendar.so and looks them up by name, the same names as the
// iOS side). Each crosses into Kotlin (dev.taqi.dn_calendar.DnCalendarBridge)
// over JNI.

#include <android/log.h>
#include <jni.h>

#include <cstdint>
#include <cstring>

#define LOG_TAG "DnCalendar"
#define LOGE(...) __android_log_print(ANDROID_LOG_ERROR, LOG_TAG, __VA_ARGS__)

// Same numbers as lib/src/codec.dart.
static constexpr int32_t kUnavailable = 2;
static constexpr int32_t kInvalid = 4;

static JavaVM* g_vm = nullptr;
static jclass g_bridge = nullptr;
static jmethodID g_isAvailable = nullptr;
static jmethodID g_addEvent = nullptr;

static jmethodID staticMethod(JNIEnv* env, const char* name, const char* sig) {
    jmethodID id = env->GetStaticMethodID(g_bridge, name, sig);
    if (env->ExceptionCheck()) {
        env->ExceptionClear();
        LOGE("JNI_OnLoad: DnCalendarBridge.%s%s not found", name, sig);
        return nullptr;
    }
    return id;
}

// Runs when DnCalendarPlugin.kt loads this library, on the main thread. The
// class is resolved here because FindClass from a thread attached later sees
// only the system class loader.
JNIEXPORT jint JNICALL JNI_OnLoad(JavaVM* vm, void*) {
    g_vm = vm;
    JNIEnv* env = nullptr;
    if (vm->GetEnv(reinterpret_cast<void**>(&env), JNI_VERSION_1_6) != JNI_OK) {
        LOGE("JNI_OnLoad: GetEnv failed");
        return JNI_ERR;
    }
    jclass local = env->FindClass("dev/taqi/dn_calendar/DnCalendarBridge");
    if (local == nullptr) {
        env->ExceptionClear();
        LOGE("JNI_OnLoad: DnCalendarBridge not found");
        return JNI_VERSION_1_6;
    }
    g_bridge = static_cast<jclass>(env->NewGlobalRef(local));
    env->DeleteLocalRef(local);
    g_isAvailable = staticMethod(env, "isAvailable", "()I");
    g_addEvent = staticMethod(env, "addEvent", "([B)I");
    return JNI_VERSION_1_6;
}

// A JNIEnv for the calling thread, attaching it when the VM has never seen it.
static JNIEnv* envForThisThread(bool* attached) {
    *attached = false;
    if (g_vm == nullptr) return nullptr;
    JNIEnv* env = nullptr;
    const jint state = g_vm->GetEnv(reinterpret_cast<void**>(&env), JNI_VERSION_1_6);
    if (state == JNI_OK) return env;
    if (state == JNI_EDETACHED && g_vm->AttachCurrentThread(&env, nullptr) == JNI_OK) {
        *attached = true;
        return env;
    }
    return nullptr;
}

extern "C" JNIEXPORT int32_t DNCalIsAvailable() {
    bool attached = false;
    JNIEnv* env = envForThisThread(&attached);
    int32_t result = 0;
    if (env != nullptr && g_bridge != nullptr && g_isAvailable != nullptr) {
        result = env->CallStaticIntMethod(g_bridge, g_isAvailable);
        if (env->ExceptionCheck()) {
            env->ExceptionDescribe();
            env->ExceptionClear();
            result = 0;
        }
    }
    if (attached) g_vm->DetachCurrentThread();
    return result;
}

// [json] is UTF-8 owned by Dart, freed when this returns: it is copied into
// a Java byte[] here. A byte[] and not NewStringUTF, which expects modified
// UTF-8 and aborts on emoji. [token] is unused on Android: the answer is
// immediate.
extern "C" JNIEXPORT int32_t DNCalAddEvent(int64_t /*token*/, const char* json) {
    if (json == nullptr) return kInvalid;
    bool attached = false;
    JNIEnv* env = envForThisThread(&attached);
    if (env == nullptr || g_bridge == nullptr || g_addEvent == nullptr) {
        LOGE("DNCalAddEvent: bridge not ready");
        if (attached) g_vm->DetachCurrentThread();
        return kUnavailable;
    }
    const auto len = static_cast<jsize>(strlen(json));
    jbyteArray bytes = env->NewByteArray(len);
    int32_t result = kUnavailable;
    if (bytes != nullptr) {
        env->SetByteArrayRegion(bytes, 0, len, reinterpret_cast<const jbyte*>(json));
        result = env->CallStaticIntMethod(g_bridge, g_addEvent, bytes);
        if (env->ExceptionCheck()) {
            env->ExceptionDescribe();
            env->ExceptionClear();
            result = kUnavailable;
        }
        env->DeleteLocalRef(bytes);
    } else if (env->ExceptionCheck()) {
        env->ExceptionClear();
    }
    if (attached) g_vm->DetachCurrentThread();
    return result;
}

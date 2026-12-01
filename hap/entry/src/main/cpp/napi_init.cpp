#include "napi/native_api.h"
#include "scanner.h"

#include <chrono>
#include <cstdint>
#include <memory>

namespace {

using Clock = std::chrono::steady_clock;

struct Job {
    napi_async_work work = nullptr;
    napi_deferred deferred = nullptr;
    napi_ref bufferRef = nullptr;
    const uint8_t* data = nullptr;
    size_t bytes = 0;
    int32_t width = 0;
    int32_t height = 0;
    phoneguard::Match match;
    double scanMs = 0;
    bool failed = false;
    bool premultiplied = false;
};

void SetNumber(napi_env env, napi_value object, const char* name, double number)
{
    napi_value value = nullptr;
    napi_create_double(env, number, &value);
    napi_set_named_property(env, object, name, value);
}

void SetBool(napi_env env, napi_value object, const char* name, bool flag)
{
    napi_value value = nullptr;
    napi_get_boolean(env, flag, &value);
    napi_set_named_property(env, object, name, value);
}

void Reject(napi_env env, napi_deferred deferred, const char* message)
{
    napi_value text = nullptr;
    napi_value error = nullptr;
    napi_create_string_utf8(env, message, NAPI_AUTO_LENGTH, &text);
    napi_create_error(env, nullptr, text, &error);
    napi_reject_deferred(env, deferred, error);
}

void Execute(napi_env, void* raw)
{
    auto& job = *static_cast<Job*>(raw);
    const auto begin = Clock::now();
    try {
        job.match = phoneguard::Scan(job.data, job.bytes, job.width, job.height, job.width * 4, 4, job.premultiplied);
    } catch (...) {
        job.failed = true;
    }
    job.scanMs = std::chrono::duration<double, std::milli>(Clock::now() - begin).count();
}

void Complete(napi_env env, napi_status status, void* raw)
{
    std::unique_ptr<Job> job(static_cast<Job*>(raw));
    if (status == napi_ok && !job->failed) {
        napi_value result = nullptr;
        napi_create_object(env, &result);
        SetBool(env, result, "found", job->match.found);
        SetBool(env, result, "complete", job->match.complete);
        SetNumber(env, result, "x", job->match.x);
        SetNumber(env, result, "y", job->match.y);
        SetNumber(env, result, "width", job->match.width);
        SetNumber(env, result, "height", job->match.height);
        SetNumber(env, result, "confidence", job->match.confidence);
        SetNumber(env, result, "scanMs", job->scanMs);
        napi_resolve_deferred(env, job->deferred, result);
    } else {
        Reject(env, job->deferred, "Native scan failed");
    }
    napi_delete_reference(env, job->bufferRef);
    napi_delete_async_work(env, job->work);
}

napi_value ScanAsync(napi_env env, napi_callback_info info)
{
    auto job = std::make_unique<Job>();
    size_t count = 4;
    napi_value args[4]{};
    void* data = nullptr;
    if (napi_get_cb_info(env, info, &count, args, nullptr, nullptr) != napi_ok || count < 4 ||
        napi_get_arraybuffer_info(env, args[0], &data, &job->bytes) != napi_ok ||
        napi_get_value_int32(env, args[1], &job->width) != napi_ok ||
        napi_get_value_int32(env, args[2], &job->height) != napi_ok ||
        napi_get_value_bool(env, args[3], &job->premultiplied) != napi_ok ||
        job->width < 1 || job->width > 4096 || job->height < 1 || job->height > 4096 ||
        job->bytes != static_cast<size_t>(job->width) * job->height * 4) {
        napi_throw_type_error(env, nullptr, "Expected tightly packed RGBA pixels, width and height");
        return nullptr;
    }
    job->data = static_cast<uint8_t*>(data);
    napi_value promise = nullptr;
    if (napi_create_promise(env, &job->deferred, &promise) != napi_ok) {
        napi_throw_error(env, nullptr, "Failed to create scan promise");
        return nullptr;
    }
    napi_value name = nullptr;
    if (napi_create_string_utf8(env, "phoneguardScan", NAPI_AUTO_LENGTH, &name) != napi_ok ||
        napi_create_reference(env, args[0], 1, &job->bufferRef) != napi_ok ||
        napi_create_async_work(env, nullptr, name, Execute, Complete, job.get(), &job->work) != napi_ok ||
        napi_queue_async_work(env, job->work) != napi_ok) {
        if (job->bufferRef != nullptr) {
            napi_delete_reference(env, job->bufferRef);
        }
        if (job->work != nullptr) {
            napi_delete_async_work(env, job->work);
        }
        Reject(env, job->deferred, "Failed to queue image scan");
        return promise;
    }
    job.release();
    return promise;
}

napi_value Init(napi_env env, napi_value exports)
{
    const napi_property_descriptor descriptor{
        "scan", nullptr, ScanAsync, nullptr, nullptr, nullptr, napi_default, nullptr};
    napi_define_properties(env, exports, 1, &descriptor);
    return exports;
}

napi_module module{1, 0, nullptr, Init, "phoneguard", nullptr, {nullptr}};

}  // namespace

extern "C" __attribute__((constructor)) void RegisterPhoneGuardModule()
{
    napi_module_register(&module);
}

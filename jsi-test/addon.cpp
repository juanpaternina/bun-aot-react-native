// Addon Node-API: JSI test suite on the host engine, plus a native module installed through JSI.
#include <ApiLoaders/JSRuntimeApi.h>
#include <NodeApiJsiRuntime.h>
#include <dlfcn.h>
#include <gtest/gtest.h>
#include <jsi/test/testlib.h>
#include <cstdio>

using namespace Microsoft::NodeApiJsi;
namespace jsi = facebook::jsi;

struct SelfResolver : IFuncResolver {
  FuncPtr getFuncPtr(const char *name) override { return reinterpret_cast<FuncPtr>(dlsym(RTLD_DEFAULT, name)); }
};
static napi_env gEnv;
static JSRuntimeApi *api() {
  static SelfResolver resolver;
  static JSRuntimeApi a(&resolver);
  return &a;
}
static std::unique_ptr<jsi::Runtime> makeRuntime() {
  JSRuntimeApi::setCurrent(api());
  NodeApiEnvScope scope{gEnv};
  return makeNodeApiJsiRuntime(gEnv, api(), []() {});
}
namespace facebook::jsi {
std::vector<RuntimeFactory> runtimeGenerators() { return {RuntimeFactory([]() { return makeRuntime(); })}; }
}

static std::unique_ptr<jsi::Runtime> appRuntime;
static napi_value runTests(napi_env env, napi_callback_info info) {
  size_t argc = 1; napi_value a; char filter[1024] = "*"; size_t len;
  napi_get_cb_info(env, info, &argc, &a, nullptr, nullptr);
  if (argc) napi_get_value_string_utf8(env, a, filter, sizeof filter, &len);
  static std::string flag; flag = std::string("--gtest_filter=") + filter;
  static char name[] = "jsi", brief[] = "--gtest_brief=1", color[] = "--gtest_color=no";
  static char *argv[] = {name, nullptr, brief, color, nullptr};
  argv[1] = flag.data(); int n = 4;
  gEnv = env;
  setvbuf(stdout, nullptr, _IONBF, 0);
  testing::InitGoogleTest(&n, argv);
  int code = RUN_ALL_TESTS();
  auto *u = testing::UnitTest::GetInstance();
  printf("BENCH jsi_tests passed=%d failed=%d total=%d\n", u->successful_test_count(), u->failed_test_count(), u->test_to_run_count());
  napi_value out; napi_create_int32(env, code, &out); return out;
}
// Sample native module written with JSI only (like a React Native module).
static napi_value install(napi_env env, napi_callback_info) {
  gEnv = env;
  appRuntime = makeRuntime();
  jsi::Runtime &rt = *appRuntime;
  NodeApiEnvScope scope{env};
  jsi::Object mod(rt);
  mod.setProperty(rt, "add", jsi::Function::createFromHostFunction(rt, jsi::PropNameID::forAscii(rt, "add"), 2,
      [](jsi::Runtime &, const jsi::Value &, const jsi::Value *args, size_t) { return jsi::Value(args[0].getNumber() + args[1].getNumber()); }));
  mod.setProperty(rt, "greet", jsi::Function::createFromHostFunction(rt, jsi::PropNameID::forAscii(rt, "greet"), 1,
      [](jsi::Runtime &r, const jsi::Value &, const jsi::Value *args, size_t) {
        return jsi::Value(r, jsi::String::createFromUtf8(r, "hello " + args[0].getString(r).utf8(r)));
      }));
  rt.global().setProperty(rt, "nativeModule", mod);
  return nullptr;
}
extern "C" __attribute__((visibility("default"))) napi_value napi_register_module_v1(napi_env env, napi_value exports) {
  napi_value f;
  napi_create_function(env, "runTests", NAPI_AUTO_LENGTH, runTests, nullptr, &f); napi_set_named_property(env, exports, "runTests", f);
  napi_create_function(env, "install", NAPI_AUTO_LENGTH, install, nullptr, &f); napi_set_named_property(env, exports, "install", f);
  return exports;
}
// The adapter needs references to any value (experimental NAPI_VERSION).
extern "C" __attribute__((visibility("default"))) int32_t node_api_module_get_api_version_v1() { return 2147483647; }

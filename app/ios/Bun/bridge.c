// Minimal addon: process.dlopen needs a library; everything lives in the app.
#include <dlfcn.h>
#include <node_api.h>
__attribute__((visibility("default"))) napi_value napi_register_module_v1(napi_env env, napi_value exports) {
  napi_value (*reg)(napi_env, napi_value) = dlsym(RTLD_DEFAULT, "rnbun_register");
  return reg ? reg(env, exports) : exports;
}
__attribute__((visibility("default"))) int32_t node_api_module_get_api_version_v1(void) { return 2147483647; }

// Node-API addon + C API for the host. Host->JS calls go through a threadsafe function.
#include <node_api.h>
#include <dispatch/dispatch.h>
#include <stdio.h>
#include <string.h>
static napi_threadsafe_function tsfn;
static dispatch_semaphore_t ready, done;
static char reply[512];
typedef struct { int arg; } Msg;
static void callJs(napi_env env, napi_value fn, void *ctx, void *data) {
  Msg *m = data; napi_value arg, undef, out; size_t len;
  napi_create_int32(env, m->arg, &arg); napi_get_undefined(env, &undef);
  if (napi_call_function(env, undef, fn, 1, &arg, &out) == napi_ok)
    napi_get_value_string_utf8(env, out, reply, sizeof reply, &len);
  else strcpy(reply, "JS error");
  dispatch_semaphore_signal(done);
}
static napi_value jsStart(napi_env env, napi_callback_info info) {
  size_t argc = 1; napi_value fn, name;
  napi_get_cb_info(env, info, &argc, &fn, NULL, NULL);
  napi_create_string_utf8(env, "host", NAPI_AUTO_LENGTH, &name);
  napi_create_threadsafe_function(env, fn, NULL, name, 0, 1, NULL, NULL, NULL, callJs, &tsfn);
  dispatch_semaphore_signal(ready);
  return NULL;
}
static napi_value jsAdd(napi_env env, napi_callback_info info) {
  size_t argc = 2; napi_value a[2], out; int32_t x, y;
  napi_get_cb_info(env, info, &argc, a, NULL, NULL);
  napi_get_value_int32(env, a[0], &x); napi_get_value_int32(env, a[1], &y);
  napi_create_int32(env, x + y, &out); return out;
}
__attribute__((visibility("default"))) napi_value napi_register_module_v1(napi_env env, napi_value exports) {
  napi_value f;
  napi_create_function(env, "start", NAPI_AUTO_LENGTH, jsStart, NULL, &f); napi_set_named_property(env, exports, "start", f);
  napi_create_function(env, "add", NAPI_AUTO_LENGTH, jsAdd, NULL, &f); napi_set_named_property(env, exports, "add", f);
  return exports;
}
__attribute__((constructor)) static void init(void) { ready = dispatch_semaphore_create(0); done = dispatch_semaphore_create(0); }
int bridge_wait_ready(int ms) { return dispatch_semaphore_wait(ready, dispatch_time(DISPATCH_TIME_NOW, ms * 1000000ll)) == 0; }
const char *bridge_call(int n) {
  static Msg m; m.arg = n;
  napi_call_threadsafe_function(tsfn, &m, napi_tsfn_blocking);
  if (dispatch_semaphore_wait(done, dispatch_time(DISPATCH_TIME_NOW, 5000 * 1000000ll))) return "timeout";
  return reply;
}

// Replaces Hermes with Bun AoT (loaded as a library) through JSI over Node-API.
#import "BunRuntime.h"
#import <objc/runtime.h>
#import <react/runtime/JSRuntimeFactory.h>
#import <react/runtime/JSRuntimeFactoryCAPI.h>
#import <cxxreact/MessageQueueThread.h>
#include <dlfcn.h>
#include <mach-o/dyld.h>
#include <mach/mach.h>
#include <sys/sysctl.h>
#import <React/RCTLog.h>
#include <string>
#include "ApiLoaders/JSRuntimeApi.h"
#include "NodeApiJsiRuntime.h"

using namespace Microsoft::NodeApiJsi;
namespace jsi = facebook::jsi;

// ---- Memory and library loading (see lib/host.c) ----
static vm_address_t cageSlot;
static const vm_size_t cageSlotSize = 1024ull << 20;
__attribute__((constructor)) static void reserveCageSlot(void) {
  if (vm_map(mach_task_self(), &cageSlot, cageSlotSize, (32ull << 30) - 1, VM_FLAGS_ANYWHERE, MEMORY_OBJECT_NULL, 0, 0,
             VM_PROT_NONE, VM_PROT_ALL, VM_INHERIT_DEFAULT)) cageSlot = 0;
}
extern "C" __attribute__((visibility("default"), used)) kern_return_t aotx_vm_map(vm_map_t t, uint64_t *addr, uint64_t size, uint64_t mask,
    int flags, mem_entry_name_port_t obj, uint64_t off, boolean_t copy, vm_prot_t cur, vm_prot_t max, vm_inherit_t inh) {
  extern kern_return_t mach_vm_map(vm_map_t, uint64_t *, uint64_t, uint64_t, int, mem_entry_name_port_t, uint64_t, boolean_t, vm_prot_t, vm_prot_t, vm_inherit_t) __asm("_mach_vm_map");
  if (mask == (32ull << 30) - 1 && cageSlot) { vm_deallocate(mach_task_self(), cageSlot, cageSlotSize); cageSlot = 0; }
  if ((flags & VM_FLAGS_ANYWHERE) && mask >= (64ull << 20) - 1 && mask < (32ull << 30) - 1) *addr = 0;
  return mach_vm_map(t, addr, size, mask, flags, obj, off, copy, cur, max, inh);
}
static const struct mach_header *aotHeader;
extern "C" __attribute__((visibility("default"), used)) const struct mach_header *AOTGetMachExecuteHeader(void) {
  if (!aotHeader)
    for (uint32_t i = 0; i < _dyld_image_count(); i++)
      if (strstr(_dyld_get_image_name(i), "libaot")) aotHeader = _dyld_get_image_header(i);
  return aotHeader ? aotHeader : _dyld_get_image_header(0);
}

// ---- Node-API environment (lives on React Native's JS thread) ----
struct SelfResolver : IFuncResolver {
  FuncPtr getFuncPtr(const char *name) override { return reinterpret_cast<FuncPtr>(dlsym(RTLD_DEFAULT, name)); }
};
static JSRuntimeApi *api() {
  static SelfResolver resolver;
  static JSRuntimeApi a(&resolver);
  return &a;
}
static napi_env gEnv;
static napi_ref gDrain, gRunBundle, gQueue;
static dispatch_semaphore_t envReady;
static std::atomic<bool> loopRunning{false};

static napi_value refValue(napi_ref ref) { napi_value v; api()->napi_get_reference_value(gEnv, ref, &v); return v; }
static void callGlobalRef(napi_ref ref) {
  napi_value undef, out;
  api()->napi_get_undefined(gEnv, &undef);
  if (api()->napi_call_function(gEnv, undef, refValue(ref), 0, nullptr, &out) == napi_pending_exception) {
    napi_value e, s; char buf[2048]; size_t len = 0;
    api()->napi_get_and_clear_last_exception(gEnv, &e);
    api()->napi_coerce_to_string(gEnv, e, &s);
    api()->napi_get_value_string_utf8(gEnv, s, buf, sizeof buf, &len);
    NSLog(@"BENCH JS error: %s", buf);
  }
}
// Microtasks: Node-API does not expose them; bun:jsc.drainMicrotasks and queueMicrotask are used.
extern "C" __attribute__((visibility("default"), used)) napi_status jsr_drain_microtasks(napi_env, int32_t, bool *result) {
  callGlobalRef(gDrain);
  if (result) *result = true;
  return napi_ok;
}
extern "C" __attribute__((visibility("default"), used)) napi_status jsr_queue_microtask(napi_env env, napi_value callback) {
  // gQueue is Bun's original queueMicrotask: React Native replaces the global with one that calls in here.
  napi_value global, out;
  api()->napi_get_global(env, &global);
  return api()->napi_call_function(env, global, refValue(gQueue), 1, &callback, &out);
}

// Called from JS: hands over the functions and stays serving the JS thread's run loop. Never returns.
static napi_value jsRunLoop(napi_env env, napi_callback_info info) {
  size_t argc = 3; napi_value args[3];
  api()->napi_get_cb_info(env, info, &argc, args, nullptr, nullptr);
  gEnv = env;
  api()->napi_create_reference(env, args[0], 1, &gDrain);
  api()->napi_create_reference(env, args[1], 1, &gRunBundle);
  api()->napi_create_reference(env, args[2], 1, &gQueue);
  CFRunLoopSourceContext ctx = {};
  CFRunLoopSourceRef keep = CFRunLoopSourceCreate(NULL, 0, &ctx);
  CFRunLoopAddSource(CFRunLoopGetCurrent(), keep, kCFRunLoopDefaultMode);
  loopRunning = true;
  dispatch_semaphore_signal(envReady);
  NSLog(@"BENCH Bun ready on the JS thread");
  CFRunLoopRun();
  return nullptr;
}
extern "C" __attribute__((visibility("default"), used)) napi_value rnbun_register(napi_env env, napi_value exports) {
  JSRuntimeApi::setCurrent(api());
  napi_value f;
  api()->napi_create_function(env, "runLoop", NAPI_AUTO_LENGTH, jsRunLoop, nullptr, &f);
  api()->napi_set_named_property(env, exports, "runLoop", f);
  return exports;
}

// ---- The JS thread: React Native's NSThread runs Bun's main() ----
typedef int (*BunMain)(int, char **);
@implementation BunRuntime
+ (BOOL)enabled { return ![NSProcessInfo.processInfo.arguments containsObject:@"-hermes"]; }
// For measuring: visible console.log, milliseconds since process start and memory after 6 s.
+ (void)startMetrics {
  RCTSetLogThreshold(RCTLogLevelTrace);
  RCTAddLogFunction(^(RCTLogLevel, RCTLogSource, NSString *, NSNumber *, NSString *message) {
    if ([message containsString:@"BENCH"]) NSLog(@"%@", message);
    if ([message containsString:@"BENCH END"]) {
      task_vm_info_data_t i; mach_msg_type_number_t n = TASK_VM_INFO_COUNT;
      if (task_info(mach_task_self(), TASK_VM_INFO, (task_info_t)&i, &n) == KERN_SUCCESS)
        NSLog(@"BENCH memory_end_MB=%.1f peak_MB=%.1f", i.phys_footprint / 1048576.0, i.ledger_phys_footprint_peak / 1048576.0);
    }
  });
  struct kinfo_proc kp; size_t len = sizeof kp; int mib[] = {CTL_KERN, KERN_PROC, KERN_PROC_PID, getpid()};
  sysctl(mib, 4, &kp, &len, NULL, 0);
  struct timeval now; gettimeofday(&now, NULL);
  double ms = (now.tv_sec - kp.kp_proc.p_starttime.tv_sec) * 1e3 + (now.tv_usec - kp.kp_proc.p_starttime.tv_usec) / 1e3;
  NSLog(@"BENCH app_start ms_ago=%.0f", ms);
  dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 6 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{
    task_vm_info_data_t info; mach_msg_type_number_t count = TASK_VM_INFO_COUNT;
    if (task_info(mach_task_self(), TASK_VM_INFO, (task_info_t)&info, &count) == KERN_SUCCESS)
      NSLog(@"BENCH memory_MB=%.1f", info.phys_footprint / 1048576.0);
  });
}
+ (void)runBunThread {
  @autoreleasepool {
    pthread_setname_np("com.facebook.react.runtime.JavaScript");
    CFAbsoluteTime t0 = CFAbsoluteTimeGetCurrent();
    NSString *fw = NSBundle.mainBundle.privateFrameworksPath;
    setenv("BRIDGE_PATH", [fw stringByAppendingPathComponent:@"bridge.dylib"].UTF8String, 1);
    setenv("BUN_JSC_structureHeapSizeInKB", "131072", 0);
    setenv("BUN_JSC_markedBlockCageSizeInMB", "1024", 0);
    void *lib = dlopen([fw stringByAppendingPathComponent:@"libaot.dylib"].UTF8String, RTLD_NOW | RTLD_GLOBAL);
    if (!lib) { NSLog(@"BENCH dlopen libaot: %s", dlerror()); return; }
    AOTGetMachExecuteHeader();
    NSString *entry = [NSBundle.mainBundle objectForInfoDictionaryKey:@"BunEntry"] ?: @"0x2c00";
    BunMain bunMain = (BunMain)((char *)aotHeader + strtoul(entry.UTF8String, 0, 0));
    NSLog(@"BENCH libaot loaded in %.0f ms", (CFAbsoluteTimeGetCurrent() - t0) * 1000);
    static char arg0[] = "app"; static char *argv[] = {arg0, nullptr};
    int code = bunMain(1, argv);
    NSLog(@"BENCH bunMain returned %d", code);
  }
}
// Replacement for -[RCTJSThreadManager startJSThread]: same thread, more stack, running Bun.
static void startBunJSThread(id self, SEL) {
  NSThread *thread = [[NSThread alloc] initWithTarget:[BunRuntime class] selector:@selector(runBunThread) object:nil];
  thread.name = @"com.facebook.react.runtime.JavaScript";
  thread.qualityOfService = NSQualityOfServiceUserInteractive;
  thread.stackSize = 18874368;
  object_setIvarWithStrongDefault(self, class_getInstanceVariable(object_getClass(self), "_jsThread"), thread);
  [thread start];
}
+ (void)install {
  envReady = dispatch_semaphore_create(0);
  Method m = class_getInstanceMethod(NSClassFromString(@"RCTJSThreadManager"), NSSelectorFromString(@"startJSThread"));
  if (!m) { NSLog(@"BENCH RCTJSThreadManager.startJSThread not found"); abort(); }
  method_setImplementation(m, (IMP)startBunJSThread);
}
@end

// ---- Engine for React Native ----
namespace {
// The Metro bundle is already compiled into the binary: run it instead of interpreting it.
class BunRuntimeHolder : public facebook::react::JSRuntime {
 public:
  explicit BunRuntimeHolder(std::unique_ptr<jsi::Runtime> r) : runtime_(std::move(r)) {}
  jsi::Runtime &getRuntime() noexcept override { return *runtime_; }
 private:
  std::unique_ptr<jsi::Runtime> runtime_;
};
class BunFactory : public facebook::react::JSRuntimeFactory {
 public:
  std::unique_ptr<facebook::react::JSRuntime> createJSRuntime(std::shared_ptr<facebook::react::MessageQueueThread> queue) noexcept override {
    std::unique_ptr<jsi::Runtime> runtime;
    queue->runOnQueueSync([&] {
      JSRuntimeApi::setCurrent(api());
      runtime = makeNodeApiJsiRuntime(gEnv, api(), []() {});
    });
    NSLog(@"BENCH JSI runtime created");
    return std::make_unique<BunRuntimeHolder>(std::move(runtime));
  }
};
}  // namespace

// Called by the adapter (patch in evaluateJavaScript) for the app bundle.
extern "C" bool rnbun_run_compiled_bundle(const char *sourceURL) {
  if (!sourceURL || !strstr(sourceURL, "jsbundle")) return false;
  napi_handle_scope scope; api()->napi_open_handle_scope(gEnv, &scope);
  CFAbsoluteTime t0 = CFAbsoluteTimeGetCurrent();
  callGlobalRef(gRunBundle);
  NSLog(@"BENCH AoT bundle executed in %.0f ms", (CFAbsoluteTimeGetCurrent() - t0) * 1000);
  api()->napi_close_handle_scope(gEnv, scope);
  return true;
}

@implementation BunRuntime (Factory)
+ (void *)createRuntimeFactory {
  return reinterpret_cast<void *>(static_cast<facebook::react::JSRuntimeFactory *>(new BunFactory()));
}
@end

// The adapter declares a library loader that is not used here (dlsym resolves the symbols).
namespace Microsoft::NodeApiJsi {
LibHandle LibLoader::loadLib(const char *) { return nullptr; }
FuncPtr LibLoader::getFuncPtr(LibHandle, const char *name) { return reinterpret_cast<FuncPtr>(dlsym(RTLD_DEFAULT, name)); }
}

// Loads libaot into the host process, starts Bun on a thread and calls into JS.
#include <dlfcn.h>
#include <mach-o/dyld.h>
#include <mach/mach.h>
#include <pthread.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
static int (*bun_main)(int, char **);
static double now(void) { struct timespec t; clock_gettime(CLOCK_MONOTONIC, &t); return t.tv_sec * 1e3 + t.tv_nsec / 1e6; }
static const struct mach_header *aotHeader;
__attribute__((visibility("default"), used)) const struct mach_header *AOTGetMachExecuteHeader(void) {
  if (!aotHeader)
    for (uint32_t i = 0; i < _dyld_image_count(); i++)
      if (strstr(_dyld_get_image_name(i), "libaot")) aotHeader = _dyld_get_image_header(i);
  return aotHeader ? aotHeader : _dyld_get_image_header(0);
}
static vm_address_t cageSlot;
static const vm_size_t cageSlotSize = 1024ull << 20;
// Before the UI starts: set aside the 32 GB-aligned slot so nothing else takes it.
__attribute__((constructor)) static void reserveCageSlot(void) {
  if (vm_map(mach_task_self(), &cageSlot, cageSlotSize, (32ull << 30) - 1, VM_FLAGS_ANYWHERE, MEMORY_OBJECT_NULL, 0, 0,
             VM_PROT_NONE, VM_PROT_ALL, VM_INHERIT_DEFAULT)) cageSlot = 0;
}
// iOS has a single 32 GB-aligned slot (the object cage). Bun's other aligned reservations ask for random
// addresses and sometimes land in it: their hint is dropped so they search from the bottom.
__attribute__((visibility("default"), used)) kern_return_t aotx_vm_map(vm_map_t t, uint64_t *addr, uint64_t size, uint64_t mask,
    int flags, mem_entry_name_port_t obj, uint64_t off, boolean_t copy, vm_prot_t cur, vm_prot_t max, vm_inherit_t inh) {
  extern kern_return_t mach_vm_map(vm_map_t, uint64_t *, uint64_t, uint64_t, int, mem_entry_name_port_t, uint64_t, boolean_t, vm_prot_t, vm_prot_t, vm_inherit_t);
  if ((flags & VM_FLAGS_ANYWHERE) && mask >= (64ull << 20) - 1 && mask < (32ull << 30) - 1) *addr = 0;
  uint64_t wish = *addr;
  if (mask == (32ull << 30) - 1 && cageSlot) { vm_deallocate(mach_task_self(), cageSlot, cageSlotSize); cageSlot = 0; }
  kern_return_t k = mach_vm_map(t, addr, size, mask, flags, obj, off, copy, cur, max, inh);
  if (getenv("AOT_TRACE") && size >= (64ull << 20))
    dprintf(1, "BENCH map wish=0x%llx size=%lluMB mask=0x%llx -> kr=%d 0x%llx\n", wish, size >> 20, mask, k, k ? 0 : *addr);
  return k;
}
static void *runBun(void *p) {
  static char *argv[] = {"app", NULL};
  int code = bun_main(1, argv);
  printf("BENCH bun_main returned %d\n", code); return NULL;
}
int aot_start(const char *libPath, const char *bridgePath, unsigned long entry) {
  double t0 = now();
  setenv("BRIDGE_PATH", bridgePath, 1);
  setenv("BUN_JSC_structureHeapSizeInKB", "131072", 0);
  setenv("BUN_JSC_markedBlockCageSizeInMB", "1024", 0);
  void *lib = dlopen(libPath, RTLD_NOW | RTLD_GLOBAL);
  if (!lib) { printf("BENCH dlopen libaot: %s\n", dlerror()); return 2; }
  void *bridge = dlopen(bridgePath, RTLD_NOW | RTLD_GLOBAL);
  if (!bridge) { printf("BENCH dlopen bridge: %s\n", dlerror()); return 1; }
  for (uint32_t i = 0; i < _dyld_image_count(); i++)
    if (strstr(_dyld_get_image_name(i), "libaot")) bun_main = (void *)((char *)_dyld_get_image_header(i) + entry);
  if (!bun_main) return 3;
  printf("BENCH dlopen ms=%.1f\n", now() - t0);
  pthread_attr_t a; pthread_attr_init(&a); pthread_attr_setstacksize(&a, 18874368);
  pthread_t th; pthread_create(&th, &a, runBun, NULL);
  int (*wait)(int) = dlsym(bridge, "bridge_wait_ready");
  if (!wait(10000)) { printf("BENCH JS registered nothing\n"); return 4; }
  printf("BENCH startup_to_JS ms=%.1f\n", now() - t0);
  const char *(*call)(int) = dlsym(bridge, "bridge_call");
  for (int i = 0; i < 3; i++) { double c = now(); const char *r = call(1000); printf("BENCH native->JS %.3f ms: %s\n", now() - c, r); }
  double c = now(); for (int i = 0; i < 1000; i++) call(0); printf("BENCH 1000 cross-thread round trips ms=%.1f\n", now() - c);
  return 0;
}
#ifdef HOST_MAIN
int main(int argc, char **argv) { setvbuf(stdout, NULL, _IONBF, 0); return aot_start(argv[1], argv[2], strtoul(argv[3], 0, 0)); }
#endif

// Minimal API for Swift.
const char *aot_call(int n) {
  static const char *(*call)(int);
  if (!call) call = dlsym(RTLD_DEFAULT, "bridge_call");
  return call ? call(n) : "no bridge";
}

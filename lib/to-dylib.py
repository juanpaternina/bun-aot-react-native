# Proof of concept: turns a Bun AoT executable (macOS arm64) into a loadable library.
# to-dylib.py input output platform(1=macOS, 2=iOS, 7=simulator)
import sys, struct, subprocess
src, dst, plat = sys.argv[1], sys.argv[2], sys.argv[3]
d = bytearray(open(src, "rb").read())
magic, cpu, sub, ftype, ncmds, size, flags, _ = struct.unpack_from("<8I", d, 0)
assert magic == 0xfeedfacf and ftype == 2
cmds, off, entry = [], 32, None
for _i in range(ncmds):
    cmd, csize = struct.unpack_from("<II", d, off)
    c = bytearray(d[off:off + csize]); off += csize
    if cmd == 0x80000028:            # LC_MAIN: keep the entry point and drop the command
        entry = struct.unpack_from("<Q", c, 8)[0]; continue
    if cmd == 0xE: continue          # LC_LOAD_DYLINKER
    if cmd == 0x19 and c[8:24].rstrip(b"\0") == b"__PAGEZERO":
        # Kept (fixups count segments) but without taking the 4 GB.
        struct.pack_into("<QQ", c, 24, 0xFFFFC000, 0x4000)
    cmds.append(bytes(c))
name = b"@rpath/libaot.dylib\0"; name += b"\0" * (-(24 + len(name)) % 8)
cmds.append(struct.pack("<IIIIII", 0xD, 24 + len(name), 24, 1, 0x10000, 0x10000) + name)  # LC_ID_DYLIB
blob = b"".join(cmds)
assert len(blob) <= size + 0, "does not fit in the header"
d[32:32 + size] = blob.ljust(size, b"\0")
struct.pack_into("<I", d, 12, 6)                       # MH_DYLIB
struct.pack_into("<II", d, 16, len(cmds), len(blob))
struct.pack_into("<I", d, 24, (flags & ~0x200000) | 0x100000)  # no PIE, no reexports
# _NSGetMachExecuteHeader now resolves (flat lookup) to the host, which returns libaot's header.
def redirect(d, old, new):
    assert len(old) == len(new)
    n, off = struct.unpack_from("<I", d, 16)[0], 32
    for _i in range(n):
        cmd, csize = struct.unpack_from("<II", d, off)
        if cmd == 0x80000034:
            base = struct.unpack_from("<I", d, off + 8)[0]
            _, _, imports, symbols, count, fmt, _ = struct.unpack_from("<7I", d, base)
            assert fmt == 1
            for i in range(count):
                at = base + imports + 4 * i
                v = struct.unpack_from("<I", d, at)[0]
                name = base + symbols + (v >> 9)
                if d[name:d.index(0, name)] == old:
                    struct.pack_into("<I", d, at, (v & ~0xFF) | 0xFE)
                    d[name:name + len(old)] = new
                    return
        off += csize
    raise SystemExit("import %r not found" % old)
redirect(d, b"__NSGetMachExecuteHeader", b"_AOTGetMachExecuteHeader")
redirect(d, b"_mach_vm_map", b"_aotx_vm_map")
if plat != "1":
    for old in (b"___clear_cache\0", b"_pthread_jit_write_protect_np\0"):
        d = d.replace(old, b"_getpid".ljust(len(old), b"\0"))
open(dst, "wb").write(d)
if plat != "1":
    subprocess.run(["vtool","-set-build-version",plat,"17.0","26.0","-replace","-output",dst,dst], check=True)
subprocess.run(["codesign","-f","-s","-",dst], check=True, capture_output=True)
print("entry=0x%x" % entry)

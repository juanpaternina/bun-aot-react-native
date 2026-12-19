import subprocess, resource, sys
cmd = sys.argv[1:]
r = subprocess.run(cmd, capture_output=True, text=True)
assert "checksum" in r.stdout, r.stderr[:200]
print(f"{' '.join(cmd):50s} {resource.getrusage(resource.RUSAGE_CHILDREN).ru_maxrss/1048576:.1f} MB")

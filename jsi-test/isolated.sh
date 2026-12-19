# isolated.sh <command...>: runs each test in tests.txt in its own process.
ok=0; ko=0; : > isolated.log
while read -r t; do
  out=$(JSI_FILTER="$t" "$@" 2>&1)
  if echo "$out" | grep -q 'jsi_tests passed=1 failed=0'; then ok=$((ok+1)); else ko=$((ko+1)); echo "FAIL $t" ; echo "== $t"$'\n'"$out" >> isolated.log; fi
done < tests.txt
echo "BENCH isolated passed=$ok failed=$ko"

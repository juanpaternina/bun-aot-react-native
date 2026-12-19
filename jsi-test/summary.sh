#!/bin/bash
# Summarizes a test log: totals, names of the failures and their first causes.
grep -E 'BENCH' $1; echo "-- failures:"; grep -oE '^\[  FAILED  \] Runtimes/[A-Za-z]+\.[A-Za-z0-9_]+' $1 | sed 's/.*Runtimes\///' | sort -u | tr '\n' ' '; echo
echo "-- causes:"; grep -A1 -E 'C\+\+ exception with description|: Failure$' $1 | grep -E 'description|Expected|Value of|Which' | sed -E 's/.*description "//' | sort | uniq -c | sort -rn | head -12; grep -m3 -E 'Assertion failed|panic|Segmentation' $1

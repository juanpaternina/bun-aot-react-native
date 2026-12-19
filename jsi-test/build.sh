#!/bin/bash
# build.sh <macosx|iphoneos> <output.dylib>
set -e
cd "$(dirname "$0")"
J=../node-api-jsi; G=$(echo gtest/googletest-*/googletest)
case $1 in macosx) MIN=-mmacosx-version-min=13.0;; iphoneos) MIN=-miphoneos-version-min=17.0;; esac
mkdir -p obj/$1
for f in addon.cpp $J/src/NodeApiJsiRuntime.cpp $J/src/ApiLoaders/{JSRuntimeApi,NodeApi}.cpp $J/jsi/jsi/jsi.cpp $J/jsi/jsi/test/{testlib,testlib_ext}.cpp $G/src/gtest-all.cc; do
  xcrun --sdk $1 clang++ -arch arm64 $MIN -std=c++17 -O2 -w -I$J/src -I$J/jsi -I$J/node-api -I$G/include -I$G -c $f -o obj/$1/$(basename $f).o &
done; wait
xcrun --sdk $1 clang++ -arch arm64 $MIN -shared -undefined dynamic_lookup obj/$1/*.o -o $2 2>&1 | grep -v deprecated || true

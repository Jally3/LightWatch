#!/bin/bash
set -eu
cd "$(dirname "$0")"
mkdir -p ../build
clang -O2 -c Native.c -o ../build/native.o
swiftc -module-cache-path ../build/ModuleCache -import-objc-header Native.h ../build/native.o Core.swift Floating.swift Test.swift -o ../build/check
../build/check ../build/test

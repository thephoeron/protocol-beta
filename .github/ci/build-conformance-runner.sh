#!/bin/bash
# Google's conformance test runner, built from a pinned release of protobuf.
# Leaves the program in the directory given as the argument.
set -euo pipefail
V=37.1
COMMIT=cd9ea386b0feb3983d4e9ea59bd5c07bd36f8183
TARGET=$(realpath -m "$1")
git clone --quiet --depth 1 --branch "v$V" https://github.com/protocolbuffers/protobuf.git protobuf
test "$(git -C protobuf rev-parse HEAD)" = "$COMMIT"
# Abseil and JsonCpp are fetched at the versions that this release names.
cmake -S protobuf -B build -G Ninja -DCMAKE_BUILD_TYPE=Release -DCMAKE_CXX_STANDARD=17 \
  -Dprotobuf_BUILD_TESTS=OFF -Dprotobuf_BUILD_CONFORMANCE=ON \
  -Dprotobuf_FORCE_FETCH_DEPENDENCIES=ON
cmake --build build --target conformance_test_runner
mkdir -p "$TARGET"
cp "$(find build -name conformance_test_runner -type f)" "$TARGET/"

#!/usr/bin/env bash
set -euo pipefail
export LC_ALL=C TZ=UTC

if [[ $# -ne 2 || "$(uname -m)" != aarch64 ]]; then
    printf '%s\n' 'Usage on AArch64 Linux: bash build-tdlib.sh WORK_DIRECTORY OUTPUT_DIRECTORY' >&2
    exit 2
fi

recipe_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
source "$recipe_dir/upstream.env"
upstream=https://github.com/tdlib/td.git
scratch=$(mktemp -d -- "$1/tdlib.XXXXXXXX")
source_dir="$scratch/source"
build_dir="$scratch/build"
output_dir=$2

git init -q "$source_dir"
git -C "$source_dir" fetch --depth=1 --no-tags "$upstream" "$TDLIB_COMMIT"
git -C "$source_dir" checkout --detach FETCH_HEAD

verify_checkout() {
    [[ "$(git -C "$source_dir" rev-parse HEAD)" == "$TDLIB_COMMIT" ]]
    [[ -z "$(git -C "$source_dir" status --porcelain --untracked-files=all)" ]]
}

verify_checkout
grep -Fx "project(TDLib VERSION $TDLIB_VERSION LANGUAGES CXX C)" "$source_dir/CMakeLists.txt"
export SOURCE_DATE_EPOCH
SOURCE_DATE_EPOCH=$(git -C "$source_dir" show -s --format=%ct HEAD)

cmake -S "$source_dir" -B "$build_dir" -G Ninja \
    -DCMAKE_BUILD_TYPE=Release -DBUILD_TESTING=OFF -DTD_ENABLE_LTO=OFF \
    -DOPENSSL_USE_STATIC_LIBS=ON -DZLIB_USE_STATIC_LIBS=ON \
    "-DCMAKE_C_FLAGS=-ffile-prefix-map=$scratch=/tdlib" \
    "-DCMAKE_CXX_FLAGS=-ffile-prefix-map=$scratch=/tdlib"
cmake --build "$build_dir" --target tdjson --parallel 2
verify_checkout

library="$build_dir/libtdjson.so"
elf_header=$(readelf -h "$library")
[[ "$elf_header" == *ELF64* && "$elf_header" == *AArch64* ]]
versions=$(readelf --version-info "$library")
glibc=$(printf '%s\n' "$versions" | grep -oE 'GLIBC_[0-9]+(\.[0-9]+)+' | cut -c7- | sort -V | tail -1)
if [[ -z "$glibc" || "$(printf '%s\n' "$glibc" 2.34 | sort -V | tail -1)" != 2.34 ]]; then
    printf 'Unsupported glibc requirement %s (maximum 2.34)\n' "$glibc" >&2
    exit 1
fi

mkdir -p -- "$output_dir"
install -m 644 "$library" "$output_dir/libtdjson.so"
cp -- "$source_dir/LICENSE_1_0.txt" "$output_dir/LICENSE.TDLib.txt"
(
    cd -- "$output_dir"
    sha256sum libtdjson.so > libtdjson.so.sha256
)
{
    cmake --version
    readelf -h -d --version-info "$output_dir/libtdjson.so"
    dpkg-query -W
} > "$output_dir/build-environment.txt"

export TDLIB_VERSION TDLIB_COMMIT
TDLIB_TREE=$(git -C "$source_dir" rev-parse 'HEAD^{tree}')
export TDLIB_TREE
python3 - "$output_dir/tdlib-source.json" "$glibc" <<'PY'
import json
import os
import sys
from pathlib import Path

record = {
    "source": {
        "repository": "https://github.com/tdlib/td",
        "commit": os.environ["TDLIB_COMMIT"],
        "tree": os.environ["TDLIB_TREE"],
        "version": os.environ["TDLIB_VERSION"],
        "unmodified_checkout_verified": True,
    },
    "build": {
        "architecture": "aarch64",
        "target": "tdjson",
        "glibc_required": sys.argv[2],
        "run_url": f"https://github.com/{os.environ['GITHUB_REPOSITORY']}/actions/runs/{os.environ['GITHUB_RUN_ID']}",
    },
}
Path(sys.argv[1]).write_text(json.dumps(record, indent=2) + "\n", encoding="utf-8")
PY

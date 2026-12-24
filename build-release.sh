#!/usr/bin/env bash
# Run from a clean checkout of the desired revision. Output goes to the current directory.
# Apple Silicon: install Xcode command line tools and brew install texinfo gmp mpfr
# Ubuntu: sudo apt-get install build-essential texinfo libreadline-dev libgmp-dev libmpfr-dev
set -euo pipefail

tag=${1:-}
if [[ $# != 1 || ! $tag =~ ^[a-zA-Z0-9][a-zA-Z0-9._+-]*$ ]] ||
   ! git check-ref-format "refs/tags/$tag"; then
    echo "Usage: $0 RELEASE_TAG (e.g. v2.47.1)" >&2
    exit 2
fi

src=$(cd "$(dirname "$0")" && pwd -P)
revision=$(git -C "$src" rev-parse HEAD)
repo=${GITHUB_REPOSITORY:-envenomator/binutils-gdb}
options=(
    --target=z80-none-elf --with-zstd=no --disable-sim --disable-unit-tests
    --disable-nls --disable-plugins --without-python --without-guile
    --disable-source-highlight --without-debuginfod
)
case "$(uname -s)-$(uname -m)" in
    Linux-x86_64) platform=ubuntu ;;
    Darwin-arm64)
        platform=macos_arm
        texinfo=$(brew --prefix texinfo)
        export PATH="$texinfo/bin:$PATH"
        if [[ ! -x $texinfo/bin/makeinfo ]]; then
            echo "Install dependencies with: brew install texinfo gmp mpfr" >&2
            exit 1
        fi
        gmp=$(brew --prefix gmp)
        mpfr=$(brew --prefix mpfr)
        options+=(--disable-werror --with-system-zlib --with-gmp="$gmp" --with-mpfr="$mpfr")
        ;;
    *) echo "Requires x86-64 Linux or Apple Silicon macOS" >&2; exit 1 ;;
esac

archive="$PWD/binutils_${platform}_${tag}.tar.gz"
tmp=$(mktemp -d "${TMPDIR:-/tmp}/binutils.XXXXXXXX")
trap 'rm -rf "$tmp"' EXIT
prefix="$tmp/binutils"
jobs=${JOBS:-4}
(
    cd "$tmp"
    CFLAGS=-O2 CXXFLAGS=-O2 "$src/configure" "${options[@]}" --prefix="$prefix"
    make -j"$jobs"
    make -j"$jobs" install-strip
    mkdir -p "$prefix/license"
    cp "$src/COPYING3" "$src/COPYING3.LIB" "$prefix/license/"
    cp "$src/readme.txt" "$prefix/"
    {
        echo 'Upstream release: binutils-2_47 (6ce87bbc521cf46eaee9a1f7ef61cee2cdfb3e32)'
        echo "Release: $tag"
        echo "Commit: $revision"
        echo "Source: https://github.com/$repo/tree/$revision"
    } > "$prefix/source-info.txt"
    tar -chzf package.tar.gz --exclude=z80-none-elf --exclude=lib binutils
)
mv "$tmp/package.tar.gz" "$archive"
echo "Created $archive"

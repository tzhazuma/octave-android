#!/usr/bin/env bash
# Cross-build FFTW + OpenBLAS (pure C LAPACK) on Linux/macOS and verify Octave/gnuplot patches.
# Intended for GitHub Actions ubuntu-latest and reproducible locally on WSL with NDK 28.2.
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
OCTAVE_VER="${OCTAVE_VERSION:-11.3.0}"
GNUplot_VER="${GNUPLOT_VERSION:-6.0.0}"
WORK="${OCTAVE_ANDROID_ROOT:-$(pwd)/_octave-ci-work}"
export OCTAVE_ANDROID_ROOT="$WORK"
export ANDROID_HOME="${ANDROID_HOME:-$HOME/android-sdk}"
export ANDROID_NDK_ROOT="${ANDROID_NDK_ROOT:-$ANDROID_HOME/ndk/28.2.13676358}"
export ANDROID_NDK_HOME="$ANDROID_NDK_ROOT"
export JOBS="${JOBS:-4}"

mkdir -p "$WORK/src" "$WORK/logs" "$WORK/dist"
cd "$HERE"

echo "==> Downloading sources (octave $OCTAVE_VER, fftw 3.3.10, OpenBLAS 0.3.34, gnuplot $GNUplot_VER)"
fetch() { # url dest
  if [ ! -s "$2" ]; then
    # Deliberately no --retry-all-errors: 404 means wrong URL and must fail fast.
    curl -fL --retry 4 --retry-delay 3 --retry-connrefused --connect-timeout 20 -o "$2" "$1"
  fi
}
fetch "https://ftp.gnu.org/gnu/octave/octave-$OCTAVE_VER.tar.gz" "$WORK/src/octave-$OCTAVE_VER.tar.gz"
fetch "https://www.fftw.org/fftw-3.3.10.tar.gz" "$WORK/src/fftw-3.3.10.tar.gz"
fetch "https://github.com/OpenMathLib/OpenBLAS/archive/refs/tags/v0.3.34.tar.gz" "$WORK/src/OpenBLAS-0.3.34.tar.gz"
fetch "https://downloads.sourceforge.net/project/gnuplot/gnuplot/$GNUplot_VER/gnuplot-$GNUplot_VER.tar.gz" "$WORK/src/gnuplot-$GNUplot_VER.tar.gz"

for d in "octave-$OCTAVE_VER" "fftw-3.3.10" "OpenBLAS-0.3.34" "gnuplot-$GNUplot_VER"; do
  if [ ! -d "$WORK/src/$d" ]; then
    tar -xzf "$WORK/src/$d.tar.gz" -C "$WORK/src"
  fi
done

REPORT="$WORK/dist/octave-ci-report.md"
{
  echo "# Octave Android Linux NDK cross-build & patch report"
  echo ""
  echo "- Date (UTC): $(date -u +%Y-%m-%dT%H:%M:%SZ)"
  echo "- Runner: $(uname -a)"
  echo "- NDK: $ANDROID_NDK_ROOT"
  echo "- Octave target version: **$OCTAVE_VER** (latest stable on ftp.gnu.org)"
  echo ""
  echo "## 1. Patch apply checks on pristine sources"
  echo ""
  echo "| Patch | Target source | Result |"
  echo "|---|---|---|"
} > "$REPORT"

check_patch() { # patchfile dir label plevel
  if (cd "$2" && git apply -p"$4" --check "$1") 2>"$WORK/logs/apply_err.txt"; then
    echo "| \`$(basename "$1")\` | $3 | ✅ applies cleanly (git apply -p$4 --check) |" >> "$REPORT"
    return 0
  else
    local err
    err=$(tail -2 "$WORK/logs/apply_err.txt" | tr '\n' ' ')
    echo "| \`$(basename "$1")\` | $3 | ❌ fails: $err |" >> "$REPORT"
    return 1
  fi
}

set +e
OCT_OK=1; check_patch "$HERE/patches/octave-android-gles-surface-format.patch" "$WORK/src/octave-$OCTAVE_VER" "Octave $OCTAVE_VER" 1 || OCT_OK=0
GP_OK=1; check_patch "$HERE/patches/gnuplot-android.patch" "$WORK/src/gnuplot-$GNUplot_VER" "gnuplot $GNUplot_VER" 1 || GP_OK=0
set -e

{
  echo ""
  echo "## 2. Cross-compiled dependency libraries (real NDK build, not prebuilt download)"
  echo ""
} >> "$REPORT"

echo "==> Running scripts/build_fftw.sh"
if ! bash scripts/build_fftw.sh >> "$WORK/logs/fftw_script.log" 2>&1; then
  echo "FFTW SCRIPT FAILED — inner logs:"
  for f in fftw_script.log fftw_configure.log fftw_make.log fftw_install.log; do
    [ -f "$WORK/logs/$f" ] && { echo "--- $f ---"; tail -50 "$WORK/logs/$f"; }
  done
  exit 1
fi

echo "==> Running scripts/build_openblas.sh (OPENBLAS_MODE=clapack)"
if ! OPENBLAS_MODE=clapack bash scripts/build_openblas.sh >> "$WORK/logs/openblas_script.log" 2>&1; then
  echo "OPENBLAS SCRIPT FAILED — inner logs:"
  for f in openblas_script.log openblas_clapack_make.log; do
    [ -f "$WORK/logs/$f" ] && { echo "--- $f ---"; tail -60 "$WORK/logs/$f"; }
  done
  exit 1
fi

NDK_PREB="$ANDROID_NDK_ROOT/toolchains/llvm/prebuilt/linux-x86_64/bin"
READELF="$NDK_PREB/llvm-readelf"
FFTW_SO=$(find "$WORK/prefix/arm64-v8a/fftw/lib" -maxdepth 1 -name 'libfftw3.so*' ! -type l | head -1)
BLAS_SO=$(find "$WORK/prefix/arm64-v8a/openblas/lib" "$WORK/src/OpenBLAS-0.3.34" -maxdepth 1 -type f -name 'libopenblas*.so*' 2>/dev/null | head -1)
[ -f "$FFTW_SO" ] || { echo "FFTW .so missing"; exit 1; }
[ -f "$BLAS_SO" ] || { echo "OpenBLAS .so missing"; exit 1; }

for so in "$FFTW_SO" "$BLAS_SO"; do
  machine=$("$READELF" -h "$so" | grep Machine | tr -s ' ')
  needed=$("$READELF" -d "$so" | grep NEEDED | tr -s ' ' | tr '\n' ' ')
  echo "- \`$(basename "$so")\` ($(wc -c < "$so" | tr -d ' ') bytes): $machine; NEEDED: \`$needed\`" >> "$REPORT"
done

# Package prefix includes and libs for both libraries
PKGDIR="$WORK/pkg/octave-11.3.0-deps-arm64"
rm -rf "$WORK/pkg" && mkdir -p "$PKGDIR"
for sub in fftw openblas; do
  mkdir -p "$PKGDIR/$sub"
  cp -a "$WORK/prefix/arm64-v8a/$sub/lib" "$PKGDIR/$sub/" 2>/dev/null || true
  cp -a "$WORK/prefix/arm64-v8a/$sub/include" "$PKGDIR/$sub/" 2>/dev/null || true
done
# Keep only real .so symlinks/files (clean dangling links if any)
find "$PKGDIR" -xtype l -delete || true

TGZ="$WORK/dist/octave-$OCTAVE_VER-deps-fftw-openblas-arm64-ndk28.tar.gz"
tar -czf "$TGZ" -C "$WORK/pkg" "$(basename "$PKGDIR")"
(cd "$WORK/dist" && sha256sum "$(basename "$TGZ")" > SHA256SUMS.txt)

{
  echo ""
  echo "打包产物：\`$(basename "$TGZ")\` ($(wc -c < "$TGZ" | tr -d ' ') bytes)"
  echo "SHA256SUMS 见同名 Release 资产。"
  echo ""
  echo "## 3. 说明"
  echo ""
  echo "- FFTW 3.3.10 与 OpenBLAS 0.3.34（\`C_LAPACK=1\` 纯 C LAPACK）在本轮 Linux 环境真实交叉编译并校验为 AArch64 ELF。"
  echo "- 完整 Octave Qt GUI APK 仍需交叉 Qt 前缀与 flang 运行时多步构建，本轮未重打完整 APK；已有 Release APK 保持原发布状态。"
  echo "- Octave 补丁检查结果：$([ $OCT_OK -eq 1 ] && echo '适用' || echo '需刷新')；gnuplot 补丁：$([ $GP_OK -eq 1 ] && echo '适用' || echo '需刷新')。"
} >> "$REPORT"

echo "==> Report:"
cat "$REPORT"
echo "$WORK/dist"

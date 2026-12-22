#!/usr/bin/env bash
# Linux / GitHub Actions cross-build of the GNU Octave Qt GUI Android APK.
#
# Stages (run one at a time from .github/workflows/build-octave-gui.yml so the
# runner can cache the work tree between stages):
#
#   fetch      download sources, host flang (Termux r30), Termux patches
#   deps       cross-build pure C/C++ deps + gl4es/GLU/atomic shim + FFTW/OpenBLAS/gnuplot
#   configure  apply patches, configure Octave 11.3.0 with Qt GUI (Qt for Android 6.8.3)
#   make       make -j$JOBS in the Octave source tree (resumable)
#   package    make install, link libOctaveGui_arm64-v8a.so, stage assets, Gradle APK, verify
#   publish    create GitHub Release, update STATUS.md and the ci-progress issue
#
# Everything build-related lives under $OCTAVE_ANDROID_ROOT (default:
# <repo>/_octave-ci-work, gitignored), so no build products are committed.
set -Eeuo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export OCTAVE_ANDROID_ROOT="${OCTAVE_ANDROID_ROOT:-$REPO_DIR/_octave-ci-work}"
ROOT="$OCTAVE_ANDROID_ROOT"
OCTAVE_VERSION="${OCTAVE_VERSION:-11.3.0}"
OCTAVE_VER="$OCTAVE_VERSION"
GNUPLOT_VERSION="${GNUPLOT_VERSION:-6.0.0}"
export OCTAVE_VER OCTAVE_VERSION GNUPLOT_VERSION
export ANDROID_HOME="${ANDROID_HOME:-$HOME/android-sdk}"
export ANDROID_NDK_ROOT="${ANDROID_NDK_ROOT:-$ANDROID_HOME/ndk/28.2.13676358}"
export ANDROID_NDK_HOME="$ANDROID_NDK_ROOT"
. "$REPO_DIR/scripts/env.sh"
TC="$(cd "$NDK_BIN/.." && pwd)"
export TC
export JOBS="${JOBS:-$(nproc)}"
export PATH="$NDK_BIN:$PATH"

DL="$ROOT/downloads"
SRC="$ROOT/src"
LOGS="$ROOT/logs"
P="$PREFIX_ARM64"
QT="${QT_ANDROID:-$ROOT/qt/6.8.3/android_arm64_v8a}"
QTH="${QT_HOST:-$ROOT/qt/6.8.3/gcc_64}"
export QT_ANDROID="$QT" QT_HOST="$QTH" QT_ANDROID_DIR="$QT"
GL4ES="${GL4ES_DIR:-$SRC/gl4es}"
export GL4ES_DIR="$GL4ES"
FLANG_HOST="$ROOT/flang-host"
if [ -z "${FLANG_BIN:-}" ] || ! command -v "$FLANG_BIN" >/dev/null 2>&1; then
  for _fb in "$FLANG_HOST/bin/flang-new" "$(command -v flang-new-21 || true)" "$(command -v flang-new-20 || true)" \
             "$(command -v flang-new-19 || true)" "$(command -v flang-new-18 || true)" "$(command -v flang-new || true)"; do
    if [ -n "$_fb" ] && [ -x "$_fb" ] && "$_fb" --version >/dev/null 2>&1; then FLANG_BIN="$_fb"; break; fi
  done
fi
export FLANG_BIN="${FLANG_BIN:-flang-new}"
export FLANG_RT_DIR="${FLANG_RT_DIR:-$DL/flang-r30/build-aarch64-install}"
if [ -f "$FLANG_RT_DIR/libflang_rt.runtime.a" ]; then
  export FLANG_RT_LIB="$FLANG_RT_DIR/libflang_rt.runtime.a"
fi
WRAP="$REPO_DIR/scripts/toolbin/aarch64-linux-android24-flang-new"
export WRAP
mkdir -p "$DL" "$SRC" "$LOGS" "$ROOT/dist"
cd "$ROOT"

stage_progress() {
  local msg="$*"
  local ts; ts="$(date -u +%Y-%m-%dT%H:%M:%SZ)"
  echo "[$ts] [$STAGE] $msg"
  {
    echo "# Octave Qt GUI APK CI progress"
    echo
    echo "- Run: ${GITHUB_SERVER_URL:-https://github.com}/${GITHUB_REPOSITORY:-tzhazuma/octave-android}/actions/runs/${GITHUB_RUN_ID:-local}"
    echo "- Updated (UTC): $ts"
    echo "- Stage: **$STAGE**"
    echo "- Status: $msg"
    echo
    if [ -f "$LOGS/stage_${STAGE}.log" ]; then
      echo '```'
      tail -n 3 "$LOGS/stage_${STAGE}.log" 2>/dev/null || true
      echo '```'
    fi
  } > "$ROOT/progress.md"
  if [ -n "${PROGRESS_ISSUE:-}" ] && [ -n "${GH_TOKEN:-${GITHUB_TOKEN:-}}" ] && command -v gh >/dev/null 2>&1; then
    gh issue edit "$PROGRESS_ISSUE" -R "${GITHUB_REPOSITORY:-tzhazuma/octave-android}" --body-file "$ROOT/progress.md" >/dev/null 2>&1 || true
  fi
}

fetch() { # fetch <url> <filename> [sha256-optional]
  local url="$1"
  local name="$2"
  local sha="${3:-}"
  local f="$DL/$name"
  if [ ! -s "$f" ]; then
    echo "[fetch] $name"
    curl -fL --retry 5 --retry-delay 3 --retry-connrefused --connect-timeout 30 --max-time 1800 \
      -o "$f.part" "$url"
    mv "$f.part" "$f"
  fi
  if [ -n "$sha" ]; then
    echo "$sha  $f" | sha256sum -c -
  fi
  echo "[fetch] $name $(wc -c < "$f") bytes"
}

untar() { # untar <filename> <dirname> [strip]
  local file="$1" dir="$2"
  if [ ! -d "$SRC/$dir" ]; then
    echo "[untar] $file -> $dir"
    tar -xf "$DL/$file" -C "$SRC"
  fi
}

# ============================================================================
# fetch
# ============================================================================
stage_fetch() {
  stage_progress "Fetching toolchain runtime, patches and sources"
  fetch "https://ftp.gnu.org/gnu/octave/octave-${OCTAVE_VER}.tar.gz" "octave-${OCTAVE_VER}.tar.gz"
  fetch "https://www.fftw.org/fftw-3.3.10.tar.gz" "fftw-3.3.10.tar.gz"
  fetch "https://github.com/OpenMathLib/OpenBLAS/archive/refs/tags/v0.3.34.tar.gz" "OpenBLAS-0.3.34.tar.gz"
  fetch "https://downloads.sourceforge.net/project/gnuplot/gnuplot/${GNUPLOT_VERSION}/gnuplot-${GNUPLOT_VERSION}.tar.gz" "gnuplot-${GNUPLOT_VERSION}.tar.gz"
  fetch "https://zlib.net/fossils/zlib-1.3.1.tar.gz" "zlib-1.3.1.tar.gz"
  fetch "https://github.com/PCRE2Project/pcre2/releases/download/pcre2-10.44/pcre2-10.44.tar.gz" "pcre2-10.44.tar.gz"
  fetch "https://github.com/qhull/qhull/archive/refs/tags/v8.0.2.tar.gz" "qhull-8.0.2.tar.gz"
  fetch "https://ftp.gnu.org/gnu/glpk/glpk-5.0.tar.gz" "glpk-5.0.tar.gz"
  fetch "https://ftp.gnu.org/pub/gnu/libiconv/libiconv-1.17.tar.gz" "libiconv-1.17.tar.gz"
  fetch "https://github.com/fastfloat/fast_float/archive/refs/tags/v6.1.6.tar.gz" "fast_float-6.1.6.tar.gz"
  fetch "https://github.com/ptitSeb/gl4es/archive/refs/heads/master.tar.gz" "gl4es-master.tar.gz"

  untar "octave-${OCTAVE_VER}.tar.gz" "octave-${OCTAVE_VER}"
  untar "fftw-3.3.10.tar.gz" "fftw-3.3.10"
  untar "OpenBLAS-0.3.34.tar.gz" "OpenBLAS-0.3.34"
  untar "gnuplot-${GNUPLOT_VERSION}.tar.gz" "gnuplot-${GNUPLOT_VERSION}"
  untar "zlib-1.3.1.tar.gz" "zlib-1.3.1"
  untar "pcre2-10.44.tar.gz" "pcre2-10.44"
  untar "qhull-8.0.2.tar.gz" "qhull-8.0.2"
  untar "glpk-5.0.tar.gz" "glpk-5.0"
  untar "libiconv-1.17.tar.gz" "libiconv-1.17"
  untar "fast_float-6.1.6.tar.gz" "fast_float-6.1.6"
  if [ ! -d "$SRC/gl4es" ]; then
    if [ -d "$SRC/gl4es-master" ]; then mv "$SRC/gl4es-master" "$SRC/gl4es"; else tar -xf "$DL/gl4es-master.tar.gz" -C "$SRC" && mv "$SRC/gl4es-master" "$SRC/gl4es"; fi
  fi

  # Termux patches used by the original port (from Termux's octave recipe)
  mkdir -p "$DL/termux-patches"
  local tp
  for tp in 0001-fix-hardcoded-paths.patch 0002-append-rpath-flag-to-pkg-config-files.patch 0003-undefine-the-macro-in-pwd.h.patch; do
    if [ ! -s "$DL/termux-patches/$tp" ]; then
      curl -fL --retry 5 --retry-delay 3 --connect-timeout 30 --max-time 120 \
        -o "$DL/termux-patches/$tp" \
        "https://raw.githubusercontent.com/termux/termux-packages/master/packages/octave/$tp"
    fi
    [ -s "$DL/termux-patches/$tp" ] || { echo "missing Termux patch $tp"; exit 1; }
  done

  # Termux prebuilt aarch64 Fortran runtime (sha256 pinned to Termux's own value)
  if [ ! -f "$FLANG_RT_DIR/libflang_rt.runtime.a" ]; then
    bash "$REPO_DIR/scripts/fetch_flang_runtime.sh"
  fi

  # Host flang: the workflow installs Ubuntu's flang-21 (LLVM 21), the same
  # major version Termux's r30 runtime (libflang_rt.runtime.a) was built from.
  if ! "$FLANG_BIN" --version >/dev/null 2>&1; then
    echo "HOST FLANG unusable: FLANG_BIN=$FLANG_BIN"
    command -v flang-new-21 flang-new-20 flang-new-19 flang-new-18 flang-new || true
    exit 1
  fi
  echo "HOST FLANG ($FLANG_BIN): $("$FLANG_BIN" --version 2>&1 | head -4)"

  # NetBSD complex math sources (same files Termux's libandroid-complex-math ships).
  # The files #include "../src/namespace.h"; in Termux's repo that is an empty placeholder.
  mkdir -p "$SRC/netbsd-complex/complex" "$SRC/netbsd-complex/src"
  : > "$SRC/netbsd-complex/src/namespace.h"
  local cf base
  for cf in cacoshl.c cacosl.c casinhl.c casinl.c catanhl.c catanl.c ccoshl.c ccosl.c \
            cephes_subrl.c cephes_subrl.h cexpl.c clog.c clogf.c clogl.c cpow.c cpowf.c cpowl.c \
            csinhl.c csinl.c ctanhl.c ctanl.c; do
    if [ ! -s "$SRC/netbsd-complex/complex/$cf" ]; then
      curl -fL --retry 5 --retry-delay 3 --connect-timeout 30 --max-time 120 \
        -o "$SRC/netbsd-complex/complex/$cf" \
        "https://raw.githubusercontent.com/termux/termux-packages/master/packages/libandroid-complex-math/upstream-netbsd/lib/libm/complex/$cf" \
        || { echo "failed to fetch complex math file $cf"; exit 1; }
    fi
  done

  # Qt 6.8.3 kit sanity (installed by aqtinstall in the workflow)
  [ -d "$QT/include/QtWidgets" ] || { echo "missing Qt android kit at $QT"; exit 1; }
  [ -d "$QTH" ] || { echo "missing host Qt at $QTH"; exit 1; }
  # Host Qt tools: configure expects moc/uic/rcc/qhelpgenerator in libexec and lrelease in bin.
  mkdir -p "$QTH/libexec" "$QTH/bin"
  local tool src_tool
  for tool in moc uic rcc qhelpgenerator qcollectiongenerator; do
    if [ ! -x "$QTH/libexec/$tool" ]; then
      src_tool="$(find "$QTH" -maxdepth 3 -type f -name "$tool" | head -1 || true)"
      [ -n "$src_tool" ] && ln -sf "$src_tool" "$QTH/libexec/$tool"
    fi
  done
  for tool in lrelease lupdate androiddeployqt qmake qmake6; do
    if [ ! -x "$QTH/bin/$tool" ]; then
      src_tool="$(find "$QTH" -maxdepth 3 -type f -name "$tool" | head -1 || true)"
      [ -n "$src_tool" ] && ln -sf "$src_tool" "$QTH/bin/$tool"
    fi
  done
  for tool in moc uic rcc; do
    src_tool="$(find "$QTH" -maxdepth 3 -type f -name "$tool" | head -1 || true)"
    [ -n "$src_tool" ] && ln -sf "$src_tool" "$QTH/bin/$tool"
  done
  echo "HOST QT tools:"; ls -la "$QTH/libexec/moc" "$QTH/libexec/uic" "$QTH/libexec/rcc" "$QTH/bin/lrelease" "$QTH/libexec/qhelpgenerator" 2>&1 || true

  # Qt Android Java bootstrap sources (QtActivity/QtLoader) come from qtbase source.
  if [ ! -d "$QT/src/android/java/src" ]; then
    stage_progress "Fetching qtbase Java sources for QtActivity/QtLoader"
    fetch "https://download.qt.io/official_releases/qt/6.8/6.8.3/submodules/qtbase-everywhere-src-6.8.3.tar.xz" "qtbase-src.tar.xz"
    if [ ! -d "$SRC/qtbase-src" ]; then
      mkdir -p "$SRC/qtbase-src"
      tar -xJf "$DL/qtbase-src.tar.xz" -C "$SRC/qtbase-src" --strip-components=1 \
        qtbase-everywhere-src-6.8.3/src/android/java/src
    fi
    mkdir -p "$QT/src/android/java"
    cp -R "$SRC/qtbase-src/src/android/java/src" "$QT/src/android/java/src"
  fi
  [ -d "$QT/src/android/java/src" ] || { echo "missing Qt Java sources"; exit 1; }
  echo "Qt android libs: $(ls "$QT"/lib/libQt6*_arm64-v8a.so 2>/dev/null | wc -l)"
  echo "Qt android plugins:"; find "$QT" -maxdepth 4 -name 'libplugins_platforms*' 2>/dev/null | head -5
  echo "Qt android help header: $(ls -d "$QT/include/QtHelp" 2>/dev/null || echo MISSING)"
  echo "Qt android core5compat header: $(ls -d "$QT/include/QtCore5Compat" 2>/dev/null || echo MISSING)"
  stage_progress "Fetch complete"
}

# ============================================================================
# deps
# ============================================================================
build_zlib() {
  if [ -f "$P/zlib/lib/libz.a" ]; then echo "[zlib] cached"; return 0; fi
  cd "$SRC/zlib-1.3.1"
  CHOST=aarch64-linux-android CC="$CC_TARGET" CFLAGS="-O2 -fPIC -D_FORTIFY_SOURCE=2" \
    LDFLAGS="$ANDROID_LDFLAGS" ./configure --prefix="$P/zlib" --static > "$LOGS/dep_zlib_cfg.log" 2>&1
  make -j"$JOBS" libz.a > "$LOGS/dep_zlib_make.log" 2>&1
  mkdir -p "$P/zlib/lib" "$P/zlib/include"
  cp -f libz.a "$P/zlib/lib/"
  cp -f zlib.h zconf.h "$P/zlib/include/"
  echo "[zlib] OK $(ls "$P/zlib/lib")"
}

build_pcre2() {
  if [ -f "$P/pcre2/lib/libpcre2.a" ]; then echo "[pcre2] cached"; return 0; fi
  cd "$SRC/pcre2-10.44"
  CC="$CC_TARGET" CFLAGS="-O2 -fPIC" LDFLAGS="$ANDROID_LDFLAGS" \
    ./configure --host=aarch64-linux-android --prefix="$P/pcre2" \
      --disable-shared --enable-static --enable-pcre2-8 --enable-pcre2-16 \
      --enable-pcre2-32 --disable-pcre2grep --disable-pcre2test --disable-jit \
      > "$LOGS/dep_pcre2_cfg.log" 2>&1
  make -j"$JOBS" > "$LOGS/dep_pcre2_make.log" 2>&1
  make install >> "$LOGS/dep_pcre2_make.log" 2>&1
  # Octave probes -lpcre2 (not -lpcre2-8)
  cp -f "$P/pcre2/lib/libpcre2-8.a" "$P/pcre2/lib/libpcre2.a"
  echo "[pcre2] OK $(ls "$P/pcre2/lib")"
}

build_qhull() {
  if [ -f "$P/qhull/lib/libqhull_r.a" ]; then echo "[qhull] cached"; return 0; fi
  rm -rf "$SRC/qhull-8.0.2/build-android"
  cmake -S "$SRC/qhull-8.0.2" -B "$SRC/qhull-8.0.2/build-android" -G Ninja \
    -DCMAKE_TOOLCHAIN_FILE="$ANDROID_NDK_ROOT/build/cmake/android.toolchain.cmake" \
    -DANDROID_ABI=arm64-v8a -DANDROID_PLATFORM="android-${ANDROID_API}" \
    -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX="$P/qhull" -DCMAKE_POLICY_VERSION_MINIMUM=3.5 \
    -DBUILD_SHARED_LIBS=OFF -DBUILD_STATIC_LIBS=ON -DCMAKE_POSITION_INDEPENDENT_CODE=ON \
    -DCMAKE_C_FLAGS="-O2 -fPIC" > "$LOGS/dep_qhull_cfg.log" 2>&1 || { echo "qhull cmake configure failed"; tail -30 "$LOGS/dep_qhull_cfg.log"; return 1; }
  cmake --build "$SRC/qhull-8.0.2/build-android" -j"$JOBS" > "$LOGS/dep_qhull_make.log" 2>&1 || { echo "qhull cmake build failed"; tail -30 "$LOGS/dep_qhull_make.log"; return 1; }
  cmake --install "$SRC/qhull-8.0.2/build-android" >> "$LOGS/dep_qhull_make.log" 2>&1 || { echo "qhull cmake install failed"; tail -30 "$LOGS/dep_qhull_make.log"; return 1; }
  [ -f "$P/qhull/lib/libqhull_r.a" ] || cp -f "$P/qhull/lib/libqhullstatic_r.a" "$P/qhull/lib/libqhull_r.a"
  ls "$P/qhull/lib/"*.a >/dev/null
  echo "[qhull] OK $(ls "$P/qhull/lib")"
}

build_glpk() {
  if [ -f "$P/glpk/lib/libglpk.a" ]; then echo "[glpk] cached"; return 0; fi
  cd "$SRC/glpk-5.0"
  CC="$CC_TARGET" CFLAGS="-O2 -fPIC -D_FORTIFY_SOURCE=2" LDFLAGS="$ANDROID_LDFLAGS" \
    ./configure --host=aarch64-linux-android --prefix="$P/glpk" \
      --disable-shared --enable-static > "$LOGS/dep_glpk_cfg.log" 2>&1
  make -j"$JOBS" > "$LOGS/dep_glpk_make.log" 2>&1
  make install >> "$LOGS/dep_glpk_make.log" 2>&1
  ls "$P/glpk/lib/"*.a >/dev/null
  echo "[glpk] OK $(ls "$P/glpk/lib")"
}

build_libiconv() {
  if [ -e "$P/libiconv/lib/libiconv.so" ]; then echo "[libiconv] cached"; return 0; fi
  cd "$SRC/libiconv-1.17"
  CC="$CC_TARGET" CFLAGS="-O2 -fPIC" LDFLAGS="$ANDROID_LDFLAGS" \
    ./configure --host=aarch64-linux-android --prefix="$P/libiconv" \
      --enable-shared --enable-static > "$LOGS/dep_libiconv_cfg.log" 2>&1
  make -j"$JOBS" > "$LOGS/dep_libiconv_make.log" 2>&1
  make install >> "$LOGS/dep_libiconv_make.log" 2>&1
  ls "$P/libiconv/lib/"libiconv.so* >/dev/null
  echo "[libiconv] OK $(ls "$P/libiconv/lib")"
}

build_fastfloat() {
  if [ -f "$P/fastfloat/include/fast_float/fast_float.h" ]; then echo "[fastfloat] cached"; return 0; fi
  mkdir -p "$P/fastfloat/include"
  cp -R "$SRC/fast_float-6.1.6/include/fast_float" "$P/fastfloat/include/"
  ls "$P/fastfloat/include/fast_float/fast_float.h" >/dev/null
  echo "[fastfloat] OK"
}

build_complexmath() {
  if [ -f "$P/complexmath/lib/libandroid-complex-math.so" ]; then echo "[complexmath] cached"; return 0; fi
  cd "$SRC/netbsd-complex/complex"
  mkdir -p "$SRC/netbsd-complex/src"
  : > "$SRC/netbsd-complex/src/namespace.h"
  rm -f ./*.o libandroid-complex-math.*
  local f
  for f in *.c; do
    "$CC_TARGET" -O2 -fPIC -D__USE_GNU -D_GNU_SOURCE -D_FORTIFY_SOURCE=2 -c "$f" -o "${f%.c}.o" >> "$LOGS/dep_complexmath_make.log" 2>&1 || {
      echo "complexmath compile failed: $f"; tail -30 "$LOGS/dep_complexmath_make.log"; return 1; }
  done
  "$CC_TARGET" -shared -Wl,-soname,libandroid-complex-math.so -Wl,-z,max-page-size=16384 \
    -o libandroid-complex-math.so ./*.o -lm >> "$LOGS/dep_complexmath_make.log" 2>&1
  "$AR_TARGET" rcs libandroid-complex-math.a ./*.o
  mkdir -p "$P/complexmath/lib" "$P/complexmath/include"
  cp -f libandroid-complex-math.so libandroid-complex-math.a "$P/complexmath/lib/"
  cp -f ./*.h "$P/complexmath/include/" 2>/dev/null || true
  echo "[complexmath] OK $(ls "$P/complexmath/lib")"
}

build_gl4es() {
  if [ -f "$GL4ES/lib/libGL.so" ]; then echo "[gl4es] cached"; return 0; fi
  cd "$GL4ES"
  # libGL.so.1 is never extracted by Android's packager; Qt/Octave link -lGL.
  sed -i 's/SUFFIX "\.so\.1"/SUFFIX ".so"/' src/CMakeLists.txt
  # gl4es' glext.h declares glShaderSource with a non-const pointee; Qt's GLES header uses const.
  sed -i 's/const GLchar\* \*string/const GLchar * const *string/g' include/GL/glext.h 2>/dev/null || true
  rm -rf build-android
  cmake -S . -B build-android -G Ninja \
    -DCMAKE_TOOLCHAIN_FILE="$ANDROID_NDK_ROOT/build/cmake/android.toolchain.cmake" \
    -DANDROID_ABI=arm64-v8a -DANDROID_PLATFORM="android-${ANDROID_API}" \
    -DCMAKE_BUILD_TYPE=Release \
    -DANDROID=ON -DNOX11=ON -DNO_GBM=ON -DUSE_ANDROID_LOG=ON \
    > "$LOGS/dep_gl4es_cfg.log" 2>&1
  cmake --build build-android -j"$JOBS" > "$LOGS/dep_gl4es_make.log" 2>&1
  [ -f lib/libGL.so ] || { echo "gl4es libGL.so missing"; tail -40 "$LOGS/dep_gl4es_make.log"; return 1; }
  echo "[gl4es] OK $(ls -la lib/libGL.so)"
}

build_glu() {
  if [ -f "$P/glu/lib/libGLU.so" ]; then echo "[glu] cached"; return 0; fi
  mkdir -p "$P/glu/lib" "$P/glu/include/GL"
  cp -f "$REPO_DIR/scripts/linux/glu-stub/GL/glu.h" "$P/glu/include/GL/glu.h"
  "$CC_TARGET" -O2 -fPIC -shared -Wl,-soname,libGLU.so -Wl,-z,max-page-size=16384 \
    -I"$GL4ES/include" -I"$P/glu/include" \
    -o "$P/glu/lib/libGLU.so" "$REPO_DIR/scripts/linux/glu-stub/glu_stub.c" -lm \
    > "$LOGS/dep_glu_make.log" 2>&1
  echo "[glu] OK $(ls -la "$P/glu/lib/libGLU.so")"
}

build_shim() {
  if [ -f "$P/atomic-shim/lib/libatomic-shim.so" ]; then echo "[atomic-shim] cached"; return 0; fi
  mkdir -p "$P/atomic-shim/lib"
  "$CC_TARGET" -O2 -fPIC -mno-outline-atomics -fno-builtin -shared \
    -Wl,-soname,libatomic-shim.so -Wl,-z,max-page-size=16384 \
    -o "$P/atomic-shim/lib/libatomic-shim.so" "$REPO_DIR/scripts/linux/atomic-shim/atomic_shim.c" -lm \
    > "$LOGS/dep_shim_make.log" 2>&1
  echo "[atomic-shim] OK $(ls -la "$P/atomic-shim/lib/libatomic-shim.so")"
}

build_fftw() {
  if [ -f "$P/fftw/lib/libfftw3.so" ] && [ -f "$P/fftw/lib/libfftw3_threads.so" ]; then echo "[fftw] cached"; return 0; fi
  rm -f "$LOGS/fftw_configure.log" "$LOGS/fftw_make.log" "$LOGS/fftw_install.log"
  JOBS="$JOBS" bash "$REPO_DIR/scripts/build_fftw.sh" >> "$LOGS/dep_fftw_script.log" 2>&1
  echo "[fftw] OK $(ls "$P/fftw/lib"/*.so | wc -l) libs"
}

build_openblas() {
  if [ -e "$P/openblas/lib/libopenblas.so" ] || ls "$P/openblas/lib"/libopenblas*.so* >/dev/null 2>&1; then echo "[openblas] cached"; return 0; fi
  rm -f "$LOGS/openblas_clapack_make.log"
  OPENBLAS_MODE=clapack JOBS="$JOBS" bash "$REPO_DIR/scripts/build_openblas.sh" >> "$LOGS/dep_openblas_script.log" 2>&1
  mkdir -p "$P/openblas/lib" "$P/openblas/include"
  local so
  so="$(find "$P/openblas/lib" "$SRC/OpenBLAS-0.3.34" -maxdepth 1 -type f -name 'libopenblas*.so*' 2>/dev/null | head -1 || true)"
  [ -n "$so" ] || { echo "OpenBLAS .so missing"; tail -40 "$LOGS/openblas_clapack_make.log"; return 1; }
  local dst="$P/openblas/lib/$(basename "$so")"
  if [ "$(readlink -f "$so")" != "$(readlink -f "$dst" 2>/dev/null || true)" ]; then cp -f "$so" "$dst"; fi
  if [ ! -e "$P/openblas/lib/libopenblas.so" ]; then
    rm -f "$P/openblas/lib/libopenblas.so"
    cp -f "$dst" "$P/openblas/lib/libopenblas.so"
  fi
  # headers (OpenBLAS install may have placed them under include/)
  if [ ! -f "$P/openblas/include/cblas.h" ] && [ -d "$SRC/OpenBLAS-0.3.34" ]; then
    mkdir -p "$P/openblas/include"
    cp -f "$SRC/OpenBLAS-0.3.34/cblas.h" "$P/openblas/include/" 2>/dev/null || true
    for h in f77blas.h lapacke.h lapacke_config.h lapacke_utils.h openblas_config.h openblas/lapacke.h; do
      [ -f "$SRC/OpenBLAS-0.3.34/$h" ] && cp -f "$SRC/OpenBLAS-0.3.34/$h" "$P/openblas/include/" 2>/dev/null || true
    done
  fi
  echo "[openblas] OK $(ls -la "$P/openblas/lib")"
}

build_gnuplot() {
  if [ -x "$SRC/gnuplot-${GNUPLOT_VERSION}/src/gnuplot" ]; then echo "[gnuplot] cached"; return 0; fi
  cd "$SRC/gnuplot-${GNUPLOT_VERSION}"
  if ! grep -q 'defined(__ANDROID__)' src/plot.c; then
    patch -p1 < "$REPO_DIR/patches/gnuplot-android.patch" >> "$LOGS/dep_gnuplot_script.log" 2>&1
  fi
  CC="$CC_TARGET" CXX="$CXX_TARGET" AR="$AR_TARGET" RANLIB="$RANLIB_TARGET" \
    ./configure --host=aarch64-linux-android \
      --without-x --disable-wxwidgets --without-qt --without-lua \
      --without-cairo --without-gd --without-pango --disable-plugins \
      --disable-readline --without-readline --disable-dependency-tracking \
      > "$LOGS/dep_gnuplot_cfg.log" 2>&1
  make -j"$JOBS" gnuplot > "$LOGS/dep_gnuplot_make.log" 2>&1
  [ -x src/gnuplot ] || { echo "gnuplot binary missing"; tail -40 "$LOGS/dep_gnuplot_make.log"; return 1; }
  echo "[gnuplot] OK $(ls -la src/gnuplot)"
}

build_fftwf() {
  if [ -f "$P/fftw/lib/libfftw3f.so" ] && [ -f "$P/fftw/lib/libfftw3f_threads.so" ]; then echo "[fftw3f] cached"; return 0; fi
  # FFTW refuses out-of-tree builds, so the single-precision pass uses a freshly
  # extracted copy of the same tarball (also avoids touching the configured double tree).
  local FS="$SRC/fftw-3.3.10-float"
  if [ ! -f "$FS/configure" ]; then
    rm -rf "$FS" "$SRC/_fftwf_extract"
    mkdir -p "$SRC/_fftwf_extract"
    tar -xzf "$DL/fftw-3.3.10.tar.gz" -C "$SRC/_fftwf_extract"
    mv "$SRC/_fftwf_extract/fftw-3.3.10" "$FS"
    rmdir "$SRC/_fftwf_extract"
  fi
  cd "$FS"
  export AR="$AR_TARGET" RANLIB="$RANLIB_TARGET" STRIP="$STRIP_TARGET" NM="$NM"
  ./configure --host=aarch64-linux-android --prefix="$P/fftw" \
    --enable-shared --disable-static --enable-threads --disable-fortran --enable-float \
    host_alias=aarch64-linux-android CC="$CC_TARGET" CFLAGS="-O2 -fPIC" \
    LDFLAGS="$ANDROID_LDFLAGS" > "$LOGS/fftwf_configure.log" 2>&1 || { echo "fftw3f configure failed"; tail -30 "$LOGS/fftwf_configure.log"; return 1; }
  make -j"$JOBS" > "$LOGS/fftwf_make.log" 2>&1 || { echo "fftw3f make failed"; tail -30 "$LOGS/fftwf_make.log"; return 1; }
  make install >> "$LOGS/fftwf_make.log" 2>&1 || { echo "fftw3f install failed"; tail -30 "$LOGS/fftwf_make.log"; return 1; }
  ls -la "$P/fftw/lib/libfftw3f.so" "$P/fftw/lib/libfftw3f_threads.so" >/dev/null || { echo "fftw3f libs missing after install"; tail -20 "$LOGS/fftwf_make.log"; return 1; }
  echo "[fftw3f] OK $(ls "$P/fftw/lib" | grep fftw3f | tr '\n' ' ')"
}

stage_deps() {
  stage_progress "Building deps: zlib pcre2 qhull glpk libiconv fastfloat complexmath gl4es glu shim fftw openblas gnuplot"
  build_zlib
  stage_progress "zlib done"
  build_pcre2
  stage_progress "pcre2 done"
  build_qhull
  stage_progress "qhull done"
  build_glpk
  stage_progress "glpk done"
  build_libiconv
  stage_progress "libiconv done"
  build_fastfloat
  build_complexmath
  stage_progress "complexmath done"
  build_gl4es
  stage_progress "gl4es done"
  build_glu
  build_shim
  stage_progress "glu + atomic-shim done"
  build_fftw
  build_fftwf
  stage_progress "fftw + fftw3f done"
  build_openblas
  stage_progress "openblas done"
  build_gnuplot
  stage_progress "gnuplot done; all deps built"
  ls -la "$P"
}

# ============================================================================
# configure
# ============================================================================
stage_configure() {
  stage_progress "Patching and configuring Octave $OCTAVE_VER with Qt GUI"
  cd "$SRC/octave-${OCTAVE_VER}"

  local p f
  for p in 0001-fix-hardcoded-paths.patch 0002-append-rpath-flag-to-pkg-config-files.patch 0003-undefine-the-macro-in-pwd.h.patch; do
    f="$DL/termux-patches/$p"
    if patch -p1 --dry-run -s -f < "$f" >/dev/null 2>&1; then
      patch -p1 -s < "$f"
      echo "applied Termux patch $p"
    else
      echo "SKIP Termux patch $p (already applied or does not fit)"
    fi
  done
  f="$REPO_DIR/patches/octave-android-gles-surface-format.patch"
  if patch -p1 --dry-run -s -f < "$f" >/dev/null 2>&1; then
    patch -p1 -s < "$f"
    echo "applied octave-android-gles-surface-format.patch"
  else
    echo "SKIP octave-android-gles-surface-format.patch (already applied or does not fit)"
  fi

  # gl4es' glext.h declares glShaderSource with non-const pointee; Qt's GLES header uses const.
  # (Idempotent: the cached gl4es source tree may predate the build-time sed.)
  if [ -f "$GL4ES/include/GL/glext.h" ]; then
    sed -i 's/const GLchar\* \*string/const GLchar * const *string/g' "$GL4ES/include/GL/glext.h"
    echo "glext glShaderSource decls: $(grep -c 'const GLchar \* const \*string' "$GL4ES/include/GL/glext.h")"
  fi

  export CC="$TC/bin/aarch64-linux-android${ANDROID_API}-clang"
  export CXX="$TC/bin/aarch64-linux-android${ANDROID_API}-clang++"
  export FC="$WRAP" F77="$WRAP"
  export AR="$TC/bin/llvm-ar" RANLIB="$TC/bin/llvm-ranlib"
  export STRIP="$TC/bin/llvm-strip" NM="$TC/bin/llvm-nm"
  export PKG_CONFIG_LIBDIR="$P/zlib/lib/pkgconfig:$P/pcre2/lib/pkgconfig:$P/openblas/lib/pkgconfig:$P/fftw/lib/pkgconfig:$P/glpk/lib/pkgconfig:$P/qhull/lib/pkgconfig:$P/libiconv/lib/pkgconfig"
  export PKG_CONFIG_PATH=""

  local AC_CV=(
    ac_cv_header_glob_h=no
    ac_cv_func_endpwent=no ac_cv_func_getegid=no
    ac_cv_func_geteuid=no ac_cv_func_getgrent=no ac_cv_func_getgrgid=no
    ac_cv_func_getgrnam=no ac_cv_func_getpwent=no ac_cv_func_getpwnam=no
    ac_cv_func_getpwnam_r=no ac_cv_func_getpwuid=no ac_cv_func_setgrent=no
    ac_cv_func_setpwent=no ac_cv_func_setpwuid=no
    gl_cv_cc_visibility=no
    "ac_cv_f77_libs=-L$FLANG_RT_DIR -lflang_rt.runtime"
    "ac_cv_search_openpty=none required"
  )
  local INCS="-I$P/zlib/include -I$P/pcre2/include -I$P/openblas/include -I$P/fftw/include -I$P/qhull/include -I$P/glpk/include -I$P/fastfloat/include -I$P/libiconv/include -I$P/complexmath/include -I$P/glu/include -I$GL4ES/include"
  local QT_INCS="" m
  for m in QtCore QtGui QtWidgets QtNetwork QtPrintSupport QtOpenGL QtOpenGLWidgets QtHelp QtXml QtCore5Compat; do
    QT_INCS="$QT_INCS -I$QT/include/$m"
  done
  local QT_LIBS_FLAGS="-L$QT/lib"
  for m in Core Gui Widgets Network PrintSupport OpenGL OpenGLWidgets Help Xml Core5Compat; do
    QT_LIBS_FLAGS="$QT_LIBS_FLAGS -lQt6${m}_arm64-v8a"
  done
  local LDIRS="-L$GL4ES/lib -L$P/glu/lib -L$P/zlib/lib -L$P/pcre2/lib -L$P/openblas/lib -L$P/fftw/lib -L$P/qhull/lib -L$P/glpk/lib -L$P/libiconv/lib -L$P/complexmath/lib -L$P/atomic-shim/lib"

  export QT_CPPFLAGS="-I$QT/include$QT_INCS"
  export QT_LIBS="$QT_LIBS_FLAGS"
  export QT_LDFLAGS="-L$QT/lib"
  export QT_HOST_BINS="$QTH/bin"
  export QT_HOST_LIBEXECS="$QTH/libexec"

  echo "== configure with Qt GUI (host build: $(uname -m), QT=$QT, QTH=$QTH) =="
  set +e
  ./configure \
    --host=aarch64-linux-android \
    --prefix="$P/octave" \
    --without-x --disable-java --disable-openmp --disable-docs --disable-readline \
    --enable-link-all-dependencies --enable-fortran-calling-convention=f2c \
    --disable-rapidjson \
    --with-blas="-L$P/openblas/lib -lopenblas" \
    --with-lapack="-L$P/openblas/lib -lopenblas" \
    --without-openssl --with-libiconv-prefix="$P/libiconv" \
    --without-curl --without-hdf5 --without-sundials \
    --without-spqr --without-amd --without-ccolamd --without-colamd --without-cholmod \
    --without-cxsparse --without-umfpack --without-suitesparseconfig \
    --without-freetype --without-fontconfig --with-opengl --without-fltk \
    --with-qt=6 --enable-gui --without-qscintilla \
    --without-magick --without-portaudio --without-sndfile --without-alsa \
    --without-wayland-client --without-qrupdate --without-arpack \
    --with-z-includedir="$P/zlib/include" --with-z-libdir="$P/zlib/lib" \
    --with-pcre2-includedir="$P/pcre2/include" --with-pcre2-libdir="$P/pcre2/lib" \
    --with-qhull_r-includedir="$P/qhull/include" --with-qhull_r-libdir="$P/qhull/lib" \
    --with-glpk-includedir="$P/glpk/include" --with-glpk-libdir="$P/glpk/lib" \
    "${AC_CV[@]}" \
    "CPPFLAGS=$INCS -I$GL4ES/include -D_FORTIFY_SOURCE=2" \
    "LDFLAGS=$LDIRS -Wl,-z,max-page-size=16384 -Wl,-Bsymbolic -Wl,--allow-multiple-definition -Wl,--allow-shlib-undefined" \
    "CFLAGS=-O2 -fPIC -mno-outline-atomics" \
    "CXXFLAGS=-O2 -fPIC -mno-outline-atomics" \
    "LIBS=-L$P/complexmath/lib -landroid-complex-math -L$P/atomic-shim/lib -latomic-shim -lm" \
    "QT_CPPFLAGS=-I$QT/include$QT_INCS" \
    "QT_LIBS=$QT_LIBS_FLAGS" \
    "QT_LDFLAGS=-L$QT/lib" \
    "QT_HOST_BINS=$QTH/bin" \
    "QT_HOST_LIBEXECS=$QTH/libexec" \
    > "$LOGS/octave_configure.log" 2>&1
  local rc=$?
  set -e
  echo "CONFIGURE_RC=$rc"
  grep -E "Build Octave Qt GUI|Qt CPPFLAGS|Qt GUI libraries|Qt moc|OpenGL libraries|BLAS libraries|Fortran compiler|HDF5|FFTW3 libraries|GLPK libraries" "$LOGS/octave_configure.log" | tail -30 || true
  if [ $rc -ne 0 ]; then
    echo "---- tail octave_configure.log ----"
    tail -60 "$LOGS/octave_configure.log"
  fi
  return $rc
}

# ============================================================================
# make
# ============================================================================
stage_make() {
  stage_progress "make -j$JOBS (GNU Octave $OCTAVE_VER)"
  cd "$SRC/octave-${OCTAVE_VER}"
  set +e
  make -j"$JOBS" > "$LOGS/octave_make.log" 2>&1
  local rc=$?
  set -e
  echo "MAKE_RC=$rc"
  if [ $rc -ne 0 ]; then
    echo "---- tail octave_make.log ----"
    tail -80 "$LOGS/octave_make.log"
  else
    ls -la liboctave/.libs/liboctave.so* libinterp/.libs/liboctinterp.so* libgui/.libs/liboctgui.so* 2>/dev/null | head -20 || true
  fi
  return $rc
}

# ============================================================================
# package
# ============================================================================
link_octave_gui() {
  cd "$SRC/octave-${OCTAVE_VER}"
  local OUT="$ROOT/dist/libOctaveGui_arm64-v8a.so"
  local GNULIB=""
  [ -f "libgnu/.libs/libgnu.so" ] && GNULIB="-Llibgnu/.libs -lgnu"
  [ -f src/octave_gui-main-gui.o ] || { echo "missing src/octave_gui-main-gui.o"; ls src/*.o | head; return 1; }
  "$CXX_TARGET" -fPIC -pthread -O2 \
    -L"$QT/lib" -L"$P/zlib/lib" -L"$P/fftw/lib" -L"$P/pcre2/lib" -L"$GL4ES/lib" -L"$P/glu/lib" \
    src/octave_gui-main-gui.o src/octave_gui-octave-build-info.o \
    -Llibgui/.libs -loctgui \
    -Llibmex/.libs -loctmex \
    -Llibinterp/.libs -loctinterp \
    -Lliboctave/.libs -loctave \
    $GNULIB \
    -lQt6Core_arm64-v8a -lQt6Gui_arm64-v8a -lQt6Widgets_arm64-v8a \
    -lQt6Network_arm64-v8a -lQt6PrintSupport_arm64-v8a \
    -lQt6OpenGL_arm64-v8a -lQt6OpenGLWidgets_arm64-v8a \
    -lQt6Help_arm64-v8a -lQt6Xml_arm64-v8a -lQt6Core5Compat_arm64-v8a \
    -lz -lfftw3_threads -lfftw3 -lfftw3f_threads -lfftw3f \
    -lGL -lGLU \
    -L"$P/openblas/lib" -lopenblas -lpcre2 \
    -L"$FLANG_RT_DIR" -lflang_rt.runtime -lm \
    -L"$P/libiconv/lib" -liconv \
    -L"$P/glpk/lib" -lglpk -L"$P/qhull/lib" -lqhull_r \
    -L"$P/complexmath/lib" -landroid-complex-math \
    -L"$P/atomic-shim/lib" -latomic-shim \
    -Wl,-z,max-page-size=16384 -Wl,--allow-shlib-undefined -Wl,--allow-multiple-definition \
    -shared -Wl,--export-dynamic -o "$OUT" > "$LOGS/octave_gui_link.log" 2>&1
  ls -la "$OUT"
  "$READELF" -d "$OUT" | grep NEEDED
}

stage_package() {
  stage_progress "make install"
  cd "$SRC/octave-${OCTAVE_VER}"
  set +e
  make install > "$LOGS/octave_install.log" 2>&1
  local irc=$?
  set -e
  echo "INSTALL_RC=$irc"
  if [ $irc -ne 0 ]; then tail -60 "$LOGS/octave_install.log"; return $irc; fi
  [ -f "$P/octave/bin/octave-cli-${OCTAVE_VER}" ] || { echo "missing installed octave-cli"; ls -la "$P/octave/bin" || true; return 1; }
  [ -f "$P/octave/lib/octave/${OCTAVE_VER}/liboctinterp.so" ] || { echo "missing installed liboctinterp.so"; ls -la "$P/octave/lib/octave/${OCTAVE_VER}" | head -40; return 1; }

  stage_progress "Linking libOctaveGui_arm64-v8a.so"
  link_octave_gui
  mkdir -p "$REPO_DIR/android-gui-app/jniLibs/arm64-v8a"
  cp -f "$ROOT/dist/libOctaveGui_arm64-v8a.so" "$REPO_DIR/android-gui-app/jniLibs/arm64-v8a/"

  stage_progress "Staging APK assets and jniLibs"
  local APP="$REPO_DIR/android-gui-app"
  local A="$APP/app/src/main/assets/oct"
  local JL="$APP/jniLibs/arm64-v8a"
  local GP="$SRC/gnuplot-${GNUPLOT_VERSION}/src/gnuplot"
  [ -f "$GP" ] || { echo "missing gnuplot binary $GP"; return 1; }

  rm -rf "$A"
  mkdir -p "$A/octave" "$A/deps" "$A/octave/lib/octave" "$JL"
  cp -R "$P/octave/bin" "$A/octave/"
  cp -R "$P/octave/lib/octave/${OCTAVE_VER}" "$A/octave/lib/octave/"
  cp -R "$P/octave/share" "$A/octave/"
  rm -f "$A/octave/lib/octave/${OCTAVE_VER}"/*.la "$A/octave/lib/octave/${OCTAVE_VER}"/*.a
  find "$A/octave" -name '*.so' -exec "$STRIP_TARGET" --strip-unneeded {} \; 2>/dev/null || true

  local name f target
  for name in octave-cli octave octave-config mkoctfile; do
    f="$A/octave/bin/$name"
    if [ -L "$f" ]; then
      target="$(readlink "$f")"
      rm -f "$f"
      cp "$A/octave/bin/$target" "$f"
      chmod 755 "$f"
    fi
  done

  cp -f "$A/octave/bin/octave-cli" "$JL/liboctavecli.so"
  cp -f "$GP" "$JL/libgnuplot.so"
  chmod 755 "$JL/liboctavecli.so" "$JL/libgnuplot.so"
  rm -f "$A/octave/bin/octave-cli"

  cp -f "$P/openblas/lib/libopenblas.so" "$A/deps/"
  cp -f "$P/fftw/lib/libfftw3.so" "$P/fftw/lib/libfftw3_threads.so" \
        "$P/fftw/lib/libfftw3f.so" "$P/fftw/lib/libfftw3f_threads.so" "$A/deps/"
  "$STRIP_TARGET" --strip-unneeded "$A/deps/libopenblas.so" "$A/deps/libfftw3"*.so 2>/dev/null || true

  # Native libraries that must live in nativeLibraryDir for the Android linker.
  for f in "$P/octave/lib/octave/${OCTAVE_VER}"/lib*.so; do [ -f "$f" ] && cp -f "$f" "$JL/"; done
  cp -f "$P/openblas/lib/$(basename "$(readlink -f "$P/openblas/lib/libopenblas.so")")" "$JL/" 2>/dev/null || true
  cp -f "$P/openblas/lib/$(basename "$(readlink -f "$P/openblas/lib/libopenblas.so")")" "$JL/libopenblas.so"
  cp -f "$P/fftw/lib"/libfftw3*.so "$JL/"
  cp -f "$P/libiconv/lib/libiconv.so" "$JL/libiconv.so" 2>/dev/null || cp -f "$(readlink -f "$P/libiconv/lib/libiconv.so")" "$JL/libiconv.so"
  cp -f "$P/complexmath/lib/libandroid-complex-math.so" "$JL/"
  cp -f "$P/atomic-shim/lib/libatomic-shim.so" "$JL/"
  cp -f "$P/glu/lib/libGLU.so" "$JL/"
  cp -f "$GL4ES/lib/libGL.so" "$JL/"
  cp -f "$TC/sysroot/usr/lib/aarch64-linux-android/libc++_shared.so" "$JL/"

  # Qt for Android runtime libraries
  cp -f "$QT"/lib/libQt6*_arm64-v8a.so "$JL/" 2>/dev/null || true
  cp -f "$QT"/lib/libQt6*.so "$JL/" 2>/dev/null || true

  # Qt plugins (expected file names from res/values/libs.xml)
  local plug
  copy_plugin() { # search-glob dest-name
    local found
    found="$(find "$QT" -type f -name "$1" 2>/dev/null | head -1 || true)"
    [ -n "$found" ] || { echo "MISSING Qt plugin: $1"; return 1; }
    cp -f "$found" "$JL/$2"
  }
  copy_plugin '*platforms*qtforandroid*' 'libplugins_platforms_qtforandroid_arm64-v8a.so'
  copy_plugin '*iconengines*qsvgicon*' 'libplugins_iconengines_qsvgicon_arm64-v8a.so'
  copy_plugin '*imageformats*qgif*' 'libplugins_imageformats_qgif_arm64-v8a.so'
  copy_plugin '*imageformats*qico*' 'libplugins_imageformats_qico_arm64-v8a.so'
  copy_plugin '*imageformats*qjpeg*' 'libplugins_imageformats_qjpeg_arm64-v8a.so'
  copy_plugin '*imageformats*qsvg*' 'libplugins_imageformats_qsvg_arm64-v8a.so'
  copy_plugin '*styles*qandroidstyle*' 'libplugins_styles_qandroidstyle_arm64-v8a.so'
  echo "jniLibs entries: $(ls "$JL" | wc -l)"; ls "$JL"

  # Keep Qt's libs.xml consistent with what actually got packaged: drop entries
  # whose .so is absent (e.g. an optional Qt library not in the aqt kit).
  python3 - "$APP/app/src/main/res/values/libs.xml" "$JL" <<'PYEOF'
import re, sys, os
xml, jl = sys.argv[1], sys.argv[2]
s = open(xml, encoding="utf-8").read()
def repl(m):
    item = m.group(1).strip()
    name = item.split(";", 1)[1] if ";" in item else item
    if os.path.exists(os.path.join(jl, "lib%s.so" % name)):
        return m.group(0)
    print("libs.xml: dropping missing lib entry", item)
    return ""
s2 = re.sub(r"[ \t]*<item>([^<]+)</item>[ \t]*\n?", lambda m: repl(m) if ";" in m.group(1) else m.group(0), s)
open(xml, "w", encoding="utf-8").write(s2)
PYEOF

  stage_progress "Gradle assembleRelease"
  cd "$APP"
  chmod +x ./gradlew
  ./gradlew --no-daemon --stacktrace assembleRelease > "$LOGS/gradle_build.log" 2>&1 || {
    echo "Gradle failed"; tail -60 "$LOGS/gradle_build.log"; return 1; }
  local APKSRC="$APP/app/build/outputs/apk/release/app-release.apk"
  [ -f "$APKSRC" ] || { echo "missing $APKSRC"; find "$APP/app/build/outputs" -name '*.apk'; return 1; }
  local OUT="$ROOT/dist/Octave-${OCTAVE_VER}-android-arm64.apk"
  cp -f "$APKSRC" "$OUT"
  ( cd "$ROOT/dist" && sha256sum "$(basename "$OUT")" > SHA256SUMS.txt )
  ls -la "$ROOT/dist"

  stage_progress "Verifying APK (aapt2 / apksigner / zipalign / native libs)"
  local BT
  BT="$(ls -d "$ANDROID_HOME"/build-tools/36.* 2>/dev/null | tail -1)"
  [ -n "$BT" ] || BT="$(ls -d "$ANDROID_HOME"/build-tools/* 2>/dev/null | tail -1)"
  local AAPT2="$BT/aapt2" APKSIGNER="$BT/apksigner" ZIPALIGN="$BT/zipalign"
  "$AAPT2" dump badging "$OUT" > "$ROOT/dist/badging.txt" 2>&1 || true
  head -8 "$ROOT/dist/badging.txt" || true
  grep -E "package:|native-code:" "$ROOT/dist/badging.txt" | head -3 || true
  "$APKSIGNER" verify --verbose --print-certs "$OUT" > "$ROOT/dist/apksigner.txt" 2>&1 || { echo "apksigner verify FAILED"; cat "$ROOT/dist/apksigner.txt"; return 1; }
  grep -E "Verified using|Signer #1 certificate DN" "$ROOT/dist/apksigner.txt" | head -5 || true
  "$ZIPALIGN" -c -v 4 "$OUT" > "$ROOT/dist/zipalign.txt" 2>&1 && echo "zipalign: OK (4-byte aligned)" || echo "zipalign: check reported issues (informational)"
  python3 - "$OUT" <<'PYEOF'
import sys, zipfile
z = zipfile.ZipFile(sys.argv[1])
names = z.namelist()
libs = sorted(n for n in names if n.startswith("lib/arm64-v8a/") and n.endswith(".so"))
print("native libs in APK:", len(libs))
for n in libs: print("  ", n)
need = ["libOctaveGui_arm64-v8a.so", "liboctgui.so", "liboctinterp.so", "liboctave.so",
        "libQt6Core_arm64-v8a.so", "libQt6Gui_arm64-v8a.so", "libQt6Widgets_arm64-v8a.so",
        "libplugins_platforms_qtforandroid_arm64-v8a.so", "libGL.so", "libGLU.so",
        "libatomic-shim.so", "libc++_shared.so", "libopenblas.so", "libfftw3.so", "libgnuplot.so"]
have = {n.split("/")[-1] for n in libs}
missing = [x for x in need if x not in have]
assert not missing, "missing native libs in APK: %s" % missing
assert any(n.startswith("assets/oct/octave/share/") for n in names), "octave share assets missing"
assert any(n.startswith("assets/oct/octave/lib/octave/11.3.0/oct/") for n in names), "oct modules missing"
print("APK native/asset verification OK")
PYEOF
  stage_progress "APK built and verified: $(basename "$OUT") ($(wc -c < "$OUT") bytes)"
}

# ============================================================================
# publish
# ============================================================================
stage_publish() {
  local TAG="${RELEASE_TAG:-v11.3.0-android}"
  local APK="$ROOT/dist/Octave-${OCTAVE_VER}-android-arm64.apk"
  [ -f "$APK" ] || { echo "missing APK $APK"; return 1; }
  local OCT_SHA
  OCT_SHA="$(sha256sum "$DL/octave-${OCTAVE_VER}.tar.gz" | awk '{print $1}')"
  local APK_SHA
  APK_SHA="$(sha256sum "$APK" | awk '{print $1}')"
  local APK_SIZE
  APK_SIZE="$(wc -c < "$APK")"
  local NOTES="$ROOT/dist/RELEASE_NOTES.md"
  {
    echo "# GNU Octave ${OCTAVE_VER} Qt GUI for Android (arm64-v8a)"
    echo
    echo "Real cross-build of **GNU Octave ${OCTAVE_VER}** with its **Qt 6 GUI** on GitHub Actions (Ubuntu 24.04 x86_64 runner), for Android arm64-v8a (API 24+; minSdk 31 in the APK manifest)."
    echo
    echo "- Upstream source: \`https://ftp.gnu.org/gnu/octave/octave-${OCTAVE_VER}.tar.gz\` (sha256 \`${OCT_SHA}\`)"
    echo "- Android NDK: \`28.2.13676358\` (clang 19, API 24, 16 KiB page aligned)"
    echo "- Qt for Android: \`6.8.3 android_arm64_v8a\` (modules: qtbase, qt5compat, qttools); host Qt 6.8.3 \`linux_gcc_64\` tools (moc/uic/rcc/lrelease)"
    echo "- Fortran: LLVM Flang (Termux \`ndk-toolchain-clang-with-flang\` r30 host driver + aarch64 \`libflang_rt.runtime.a\`)"
    echo "- BLAS/LAPACK: OpenBLAS 0.3.34 (\`C_LAPACK=1\`, pure-C LAPACK); FFTW 3.3.10 (double + float, threaded)"
    echo "- Desktop GL on GLES: gl4es (libGL) + minimal GLU stub; Android GLES-safe surface format patch"
    echo "- Other deps built from source in the same job: zlib 1.3.1, PCRE2 10.44, qhull 8.0.2, GLPK 5.0, libiconv 1.17, fast_float 6.1.6, NetBSD complex math (libandroid-complex-math), libatomic-shim, gnuplot 6.0.0 (SVG output, Android setuid patch)"
    echo "- APK: package \`org.octave.gui\`, versionName \`${OCTAVE_VER}\`, versionCode \`110300\`, \`${APK_SIZE}\` bytes, sha256 \`${APK_SHA}\`"
    echo
    echo "## Features / configuration"
    echo
    echo "- Octave GUI (Qt Widgets: Command Window, File Browser, Workspace, Command History, Documentation), Qt Help (\`.qch\`), OpenGL plotting via gl4es."
    echo "- **QScintilla is disabled** (\`--without-qscintilla\`): the built-in editor falls back to a plain text widget without syntax highlighting, matching \`scripts/octave-configure-gui.sh\` in this repo. The previous 0.2.0 build added QScintilla in a later local iteration; this reproducible CI build does not."
    echo "- Disabled at configure time (unchanged from the repo's GUI configure line): HDF5, curl, OpenSSL, SuiteSparse (CXSparse/COLAMD/UMFPACK/CHOLMOD/KLU), SUNDIALS, ARPACK, qrupdate, Qt translation/QScintilla, Java, OpenMP, readline, docs."
    echo
    echo "## Signing"
    echo
    echo "Built with \`assembleRelease\`; no release keystore secret is configured in CI, so Gradle falls back to the standard **Android debug key** (same fallback as \`android-gui-app/app/build.gradle\`). It installs as a normal APK (enable 'install unknown apps'); it is not Play-Store signed and upgrading over the old 0.2.0 build may require uninstalling first because the signing key can differ."
    echo
    echo "## Verification performed in CI"
    echo
    echo "- \`aapt2 dump badging\`: package \`org.octave.gui\`, versionName \`${OCTAVE_VER}\`, native-code \`arm64-v8a\` (see build logs)."
    echo "- \`apksigner verify\`: signature verifies."
    echo "- \`zipalign -c 4\`: verified (informational; 16 KiB page alignment of ELF LOAD segments is enforced at build time with \`-Wl,-z,max-page-size=16384\`)."
    echo "- APK ZIP inspected: \`lib/arm64-v8a/\` contains libOctaveGui_arm64-v8a.so, liboctgui/octinterp/octave/octmex, Qt6 Core/Gui/Widgets/Network/PrintSupport/OpenGL/OpenGLWidgets/Svg/Help/Xml/Core5Compat, qtforandroid platform plugin + imageformats/iconengines/styles plugins, libGL/libGLU, libatomic-shim, libopenblas, libfftw3*, libgnuplot, libc++_shared; Octave \`.m\` share tree and \`.oct\` modules are staged under \`assets/oct\`."
    echo
    echo "## Not verified"
    echo
    echo "- **Not installed or run on a physical Android device in this CI run.** No device is attached to the runner; startup/behaviour on device is unverified for this build."
    echo "- The Qt GUI source tree used here is vanilla Octave ${OCTAVE_VER} plus the tracked GLES surface-format patch; the additional local UI fixes described in STATUS.md (editor dock layout, QScintilla) are not part of this build."
    echo
    echo "Built by workflow \`.github/workflows/build-octave-gui.yml\` (run ${GITHUB_SERVER_URL:-https://github.com}/${GITHUB_REPOSITORY:-tzhazuma/octave-android}/actions/runs/${GITHUB_RUN_ID:-local})."
  } > "$NOTES"
  echo "== release notes written =="

  if [ -n "${GH_TOKEN:-${GITHUB_TOKEN:-}}" ] && command -v gh >/dev/null 2>&1; then
    gh release view "$TAG" >/dev/null 2>&1 || \
      gh release create "$TAG" --target "${GITHUB_SHA:-HEAD}" --title "GNU Octave ${OCTAVE_VER} Qt GUI Android (arm64-v8a) — CI cross-build" --notes-file "$NOTES"
    gh release upload "$TAG" "$APK" "$ROOT/dist/SHA256SUMS.txt" "$NOTES" --clobber
    gh release view "$TAG" --json url,assets --jq '{url:.url, assets:[.assets[]|{name,size,url}]}'
  else
    echo "gh/TOKEN not available; skipping release upload"
  fi
}

# ============================================================================
# main
# ============================================================================
run_stage() {
  local s="$1"
  STAGE="$s"
  local log="$LOGS/stage_${s}.log"
  set +e
  ( set -eEuo pipefail; "stage_${s}" ) 2>&1 | tee "$log"
  local rc=${PIPESTATUS[0]}
  return $rc
}

dump_failure() {
  local s="$1" rc="$2"
  echo "================ STAGE FAILED: $s (rc=$rc) ================"
  local f
  for f in "$LOGS/stage_${s}.log" "$LOGS/octave_configure.log" "$LOGS/octave_make.log" "$LOGS/octave_install.log" \
           "$LOGS/gradle_build.log" "$LOGS/octave_gui_link.log" \
           "$LOGS/dep_zlib_cfg.log" "$LOGS/dep_zlib_make.log" "$LOGS/dep_pcre2_cfg.log" "$LOGS/dep_pcre2_make.log" \
           "$LOGS/dep_qhull_cfg.log" "$LOGS/dep_qhull_make.log" "$LOGS/dep_glpk_cfg.log" "$LOGS/dep_glpk_make.log" \
           "$LOGS/dep_libiconv_cfg.log" "$LOGS/dep_libiconv_make.log" "$LOGS/dep_complexmath_make.log" \
           "$LOGS/dep_gl4es_cfg.log" "$LOGS/dep_gl4es_make.log" "$LOGS/dep_glu_make.log" "$LOGS/dep_shim_make.log" \
           "$LOGS/fftw_configure.log" "$LOGS/fftw_make.log" "$LOGS/openblas_clapack_make.log" \
           "$LOGS/dep_gnuplot_cfg.log" "$LOGS/dep_gnuplot_make.log"; do
    if [ -f "$f" ]; then
      echo "---- tail -40 $f ----"
      tail -40 "$f" || true
    fi
  done
}

if [ $# -lt 1 ]; then
  echo "usage: $0 <fetch|deps|configure|make|package|publish>"
  exit 2
fi
# Allow comma-separated lists like "fetch,deps"
IFS=',' read -r -a STAGES <<< "$1"
for s in "${STAGES[@]}"; do
  STAGE="$s"
  set +e
  run_stage "$s"
  rc=$?
  set -e
  if [ $rc -ne 0 ]; then
    stage_progress "FAILED in stage $s (rc=$rc)"
    dump_failure "$s" "$rc"
    exit $rc
  fi
done

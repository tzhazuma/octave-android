/* Compiler-runtime helper symbols for bionic DSOs (libatomic-shim.so).
 *
 * Clang/LLVM outline-atomics lowers atomics to __aarch64_ldadd/cas/swp helper
 * calls living in libclang_rt.builtins, which is a static archive whose symbols
 * are hidden. Octave's DSOs (liboctave.so, liboctinterp.so, liboctgui.so) can
 * therefore end up with undefined references that bionic cannot satisfy. This
 * shared library provides the same symbols (plus the complex multiply/divide
 * and integer-power helpers bionic's libm lacks). Octave's shared libraries are
 * linked with -latomic-shim so it appears in DT_NEEDED.
 *
 * Build with -mno-outline-atomics -fno-builtin so the helpers themselves
 * compile to inline LL/SC loops.
 */
#include <stdint.h>
#include <math.h>

#define NOINLINE __attribute__((noinline))

/* ---- float/double complex helpers (compiler-rt ABI) ---- */

NOINLINE float _Complex __mulsc3 (float a, float b, float c, float d)
{
  float re = a * c - b * d;
  float im = a * d + b * c;
  float _Complex r;
  __real__ r = re;
  __imag__ r = im;
  return r;
}

NOINLINE double _Complex __muldc3 (double a, double b, double c, double d)
{
  double re = a * c - b * d;
  double im = a * d + b * c;
  double _Complex r;
  __real__ r = re;
  __imag__ r = im;
  return r;
}

NOINLINE float _Complex __divsc3 (float a, float b, float c, float d)
{
  float re, im;
  if (fabsf (c) < fabsf (d))
    {
      float ratio = c / d;
      float denom = c * ratio + d;
      re = (a * ratio + b) / denom;
      im = (b * ratio - a) / denom;
    }
  else
    {
      float ratio = d / c;
      float denom = d * ratio + c;
      re = (b * ratio + a) / denom;
      im = (b - a * ratio) / denom;
    }
  float _Complex r;
  __real__ r = re;
  __imag__ r = im;
  return r;
}

NOINLINE double _Complex __divdc3 (double a, double b, double c, double d)
{
  double re, im;
  if (fabs (c) < fabs (d))
    {
      double ratio = c / d;
      double denom = c * ratio + d;
      re = (a * ratio + b) / denom;
      im = (b * ratio - a) / denom;
    }
  else
    {
      double ratio = d / c;
      double denom = d * ratio + c;
      re = (b * ratio + a) / denom;
      im = (b - a * ratio) / denom;
    }
  double _Complex r;
  __real__ r = re;
  __imag__ r = im;
  return r;
}

NOINLINE float __powisf2 (float a, int b)
{
  unsigned int e = b < 0 ? -(unsigned int) b : (unsigned int) b;
  float r = 1.0f;
  float x = a;
  while (e)
    {
      if (e & 1u)
        r *= x;
      x *= x;
      e >>= 1;
    }
  return b < 0 ? 1.0f / r : r;
}

NOINLINE double __powidf2 (double a, int b)
{
  unsigned int e = b < 0 ? -(unsigned int) b : (unsigned int) b;
  double r = 1.0;
  double x = a;
  while (e)
    {
      if (e & 1u)
        r *= x;
      x *= x;
      e >>= 1;
    }
  return b < 0 ? 1.0 / r : r;
}

/* ---- aarch64 outline atomics: 3 ops x 4 sizes x 4 orders = 48 ---- */

#define DEF_ATOMICS(N, T)                                                     \
  NOINLINE T __aarch64_ldadd##N##_relax (T v, T *p)                           \
  { return __atomic_fetch_add (p, v, __ATOMIC_RELAXED); }                     \
  NOINLINE T __aarch64_swp##N##_relax (T v, T *p)                             \
  { return __atomic_exchange_n (p, v, __ATOMIC_RELAXED); }                    \
  NOINLINE T __aarch64_cas##N##_relax (T e, T d, T *p)                        \
  { __atomic_compare_exchange_n (p, &e, d, 0, __ATOMIC_RELAXED, __ATOMIC_RELAXED); return e; } \
  NOINLINE T __aarch64_ldadd##N##_acq (T v, T *p)                             \
  { return __atomic_fetch_add (p, v, __ATOMIC_ACQUIRE); }                     \
  NOINLINE T __aarch64_swp##N##_acq (T v, T *p)                               \
  { return __atomic_exchange_n (p, v, __ATOMIC_ACQUIRE); }                    \
  NOINLINE T __aarch64_cas##N##_acq (T e, T d, T *p)                          \
  { __atomic_compare_exchange_n (p, &e, d, 0, __ATOMIC_ACQUIRE, __ATOMIC_RELAXED); return e; } \
  NOINLINE T __aarch64_ldadd##N##_rel (T v, T *p)                             \
  { return __atomic_fetch_add (p, v, __ATOMIC_RELEASE); }                     \
  NOINLINE T __aarch64_swp##N##_rel (T v, T *p)                               \
  { return __atomic_exchange_n (p, v, __ATOMIC_RELEASE); }                    \
  NOINLINE T __aarch64_cas##N##_rel (T e, T d, T *p)                          \
  { __atomic_compare_exchange_n (p, &e, d, 0, __ATOMIC_RELEASE, __ATOMIC_RELAXED); return e; } \
  NOINLINE T __aarch64_ldadd##N##_acq_rel (T v, T *p)                         \
  { return __atomic_fetch_add (p, v, __ATOMIC_ACQ_REL); }                     \
  NOINLINE T __aarch64_swp##N##_acq_rel (T v, T *p)                           \
  { return __atomic_exchange_n (p, v, __ATOMIC_ACQ_REL); }                    \
  NOINLINE T __aarch64_cas##N##_acq_rel (T e, T d, T *p)                      \
  { __atomic_compare_exchange_n (p, &e, d, 0, __ATOMIC_ACQ_REL, __ATOMIC_RELAXED); return e; }

DEF_ATOMICS (1, uint8_t)
DEF_ATOMICS (2, uint16_t)
DEF_ATOMICS (4, uint32_t)
DEF_ATOMICS (8, uint64_t)

/* ---- misc libgcc-style helpers that can appear from 128-bit arithmetic ---- */

NOINLINE uint64_t __udivmoddi4 (uint64_t n, uint64_t d, uint64_t *rem)
{
  uint64_t q = n / d;
  if (rem)
    *rem = n % d;
  return q;
}

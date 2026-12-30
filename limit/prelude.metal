// What the port's functions are written over: the array, Bend's operators and its floats.
// PRECISE:  sqrt, exp and log2 as Bend calls them (precise::), else fast::.
// INLINE_ALL: no function kept as a call.
// COHERENT: the array read as Bend's program reads its heap. NO_CONTRACT: Bend's pragma against fused products.
#include <metal_stdlib>
using namespace metal;
#ifdef COHERENT
#define WORLD coherent(device) device uint*
#else
#define WORLD device uint*
#endif
#define RING const WORLD
#ifdef NO_CONTRACT
#pragma clang fp contract(off)
#endif
#define READ(i) W[i]
#define PICK(c, a, b) ((c) ? (a) : (b))
#ifdef INLINE_ALL
#define FAR inline
#else
#define FAR __attribute__((noinline))
#endif
#define NEAR inline
// The fast port hands every def a place, A, for the one word a pixel writes beside its colour.
#ifdef FAST
#define CTX A,
#define CTX0 A
#define CTXD thread uint& A,
#define CTXD0 thread uint& A
#define WRITE(i, v) A = v
#else
#define CTX
#define CTX0
#define CTXD
#define CTXD0
#define WRITE(i, v) const_cast<WORLD>(W)[i] = v
#endif
#define DIV(a, b) ((a) / (b))
#define MOD(a, b) ((a) % (b))
#ifdef PRECISE
#define SQRT precise::sqrt
#define EXP precise::exp
#define LOG2 precise::log2
#define LOG precise::log
#else
#define SQRT fast::sqrt
#define EXP fast::exp
#define LOG2 fast::log2
#define LOG fast::log
#endif
inline float fmin_(float a, float b) { return a < b ? a : b; }
inline float fmax_(float a, float b) { return a < b ? b : a; }
inline float fclamp_(float x, float a, float b) { return fmin_(fmax_(x, a), b); }
inline uint to_u32(float v) { return v >= 0.0f && v < 4294967296.0f ? uint(v) : 0u; }
inline uint shln(uint a, uint n) { return n >= 32u ? 0u : a << n; }
inline uint shrn(uint a, uint n) { return n >= 32u ? 0u : a >> n; }
inline uint log2_(uint n) { return 31u - clz(n | 1u); }

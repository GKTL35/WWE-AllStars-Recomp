// A fast stand-in for std::fma on the PS4. The Jaguar CPU has no fused multiply-add instruction, so
// libm computes every fma() in software (about 14 % of the game's CPU time in the profile). This
// gets the same result to within the last bit or so with ordinary multiplies and adds
// (Dekker's exact product + a two-sum); anything unusual (huge, tiny, infinite, NaN) still goes to std::fma.
#pragma once
#include <cmath>

static inline double wwe_fma(double a, double b, double c) {
  const double p = a * b;
  const double aa = std::fabs(a), ab = std::fabs(b), ap = std::fabs(p);
  if (!(aa < 1e150 && ab < 1e150 && std::fabs(c) < 1e300)) return std::fma(a, b, c);
  if (a == 0.0 || b == 0.0) return p + c;
  if (!(ap > 1e-280 && ap < 1e300)) return std::fma(a, b, c);
  const double K = 134217729.0;  // 2^27 + 1
  const double ta = K * a, tb = K * b;
  const double ah = ta - (ta - a), al = a - ah;
  const double bh = tb - (tb - b), bl = b - bh;
  const double e = ((ah * bh - p) + ah * bl + al * bh) + al * bl;  // a*b == p + e exactly
  const double s = p + c;
  const double bb = s - p;
  const double t = (p - (s - bb)) + (c - bb);  // p + c == s + t exactly
  return s + (t + e);
}

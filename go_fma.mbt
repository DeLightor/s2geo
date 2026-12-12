// Copyright 2019 The Go Authors. All rights reserved.
// BSD-3-Clause license: see LICENSE-GO.
// Adapted from Go math/fma.go (Go 1.27.5) to MoonBit.

// Operations on two-word unsigned integers use explicit shift bounds because
// Go's shifts of 64 or more produce zero, unlike masked hardware shifts.

///|
fn wide_shl(a : UInt64, b : UInt64, n : Int32) -> (UInt64, UInt64) {
  if n == 0 {
    (a, b)
  } else if n < 64 {
    ((a << n) | (b >> (64 - n)), b << n)
  } else if n < 128 {
    (b << (n - 64), 0UL)
  } else {
    (0UL, 0UL)
  }
}

///|
fn wide_shr_sticky(a : UInt64, b : UInt64, n : Int32) -> (UInt64, UInt64) {
  if n == 0 {
    (a, b)
  } else if n < 64 {
    let lost = b & ((1UL << n) - 1UL)
    (a >> n, (b >> n) | (a << (64 - n)) | (if lost != 0UL { 1UL } else { 0UL }))
  } else if n == 64 {
    (0UL, a | (if b != 0UL { 1UL } else { 0UL }))
  } else if n < 128 {
    let shift = n - 64
    let lost = (a & ((1UL << shift) - 1UL)) | b
    (0UL, (a >> shift) | (if lost != 0UL { 1UL } else { 0UL }))
  } else {
    (0UL, if (a | b) != 0UL { 1UL } else { 0UL })
  }
}

///|
fn fma_split(bits : UInt64) -> (Int32, Int32, UInt64) {
  let sign = (bits >> 63).to_int()
  let exponent = ((bits >> 52) & 0x7ffUL).to_int()
  let fraction = bits & 0xfffffffffffffUL
  if exponent == 0 {
    let shift = fraction.clz() - 11
    (sign, 1 - shift, fraction << shift)
  } else {
    (sign, exponent, fraction | (1UL << 52))
  }
}

///|
fn wide_mul(a : UInt64, b : UInt64) -> (UInt64, UInt64) {
  let alo = a & 0xffffffffUL
  let ahi = a >> 32
  let blo = b & 0xffffffffUL
  let bhi = b >> 32
  let x = alo * blo
  let y = ahi * blo + (x >> 32)
  let z = alo * bhi + (y & 0xffffffffUL)
  (ahi * bhi + (y >> 32) + (z >> 32), a * b)
}

///|
/// Correctly rounded fused multiply-add, including subnormals.
fn go_fma(x : Double, y : Double, z : Double) -> Double {
  let bx = x.reinterpret_as_uint64()
  let by = y.reinterpret_as_uint64()
  let bz = z.reinterpret_as_uint64()
  let infinity = 0x7ff0000000000000UL
  if x == 0.0 ||
    y == 0.0 ||
    (bx & infinity) == infinity ||
    (by & infinity) == infinity {
    return x * y + z
  }
  if z == 0.0 {
    return x * y
  }
  if (bz & infinity) == infinity {
    return z
  }
  let (xs, xe, xm) = fma_split(bx)
  let (ys, ye, ym) = fma_split(by)
  let (zs0, ze0, zm) = fma_split(bz)
  let (pmh, pml) = wide_mul(xm << 10, ym << 11)
  let mut ps = xs ^ ys
  let mut pe = xe + ye - 1023 + 1
  let normalize = ((pmh.lnot() >> 62) & 1UL).to_int()
  let (pm10, pm20) = wide_shl(pmh, pml, normalize)
  let mut pm1 = pm10
  let mut pm2 = pm20
  pe = pe - normalize
  let mut zs = zs0
  let mut ze = ze0
  let mut zm1 = zm << 10
  let mut zm2 = 0UL
  if pe < ze || (pe == ze && pm1 < zm1) {
    let tps = ps
    ps = zs
    zs = tps
    let tpe = pe
    pe = ze
    ze = tpe
    let tm1 = pm1
    pm1 = zm1
    zm1 = tm1
    let tm2 = pm2
    pm2 = zm2
    zm2 = tm2
  }
  if ps != zs && pe == ze && pm1 == zm1 && pm2 == zm2 {
    return 0.0
  }
  let (shift1, shift2) = wide_shr_sticky(zm1, zm2, pe - ze)
  zm1 = shift1
  zm2 = shift2
  let mut m = 0UL
  if ps == zs {
    let low = pm2 + zm2
    let carry = if low < pm2 { 1UL } else { 0UL }
    pm1 = pm1 + zm1 + carry
    pm2 = low
    pe = pe - ((pm1.lnot() >> 63) & 1UL).to_int()
    let (_, mantissa) = wide_shr_sticky(pm1, pm2, 64 + (pm1 >> 63).to_int())
    m = mantissa
  } else {
    let borrow = if pm2 < zm2 { 1UL } else { 0UL }
    pm2 = pm2 - zm2
    pm1 = pm1 - zm1 - borrow
    let nz = if pm1 == 0UL { 64 + pm2.clz() } else { pm1.clz() }
    pe = pe - nz
    let (mantissa, low) = wide_shl(pm1, pm2, nz - 1)
    m = mantissa | (if low != 0UL { 1UL } else { 0UL })
  }
  if pe > 2045 || (pe == 2045 && (m + (1UL << 9)) >> 63 == 1UL) {
    return ((ps.to_uint64() << 63) | infinity).reinterpret_as_double()
  }
  if pe < 0 {
    let n = -pe
    let lost = if n >= 64 { m } else { m & ((1UL << n) - 1UL) }
    m = (if n >= 64 { 0UL } else { m >> n }) |
      (if lost != 0UL { 1UL } else { 0UL })
    pe = 0
  }
  let tie = (m & ((1UL << 10) - 1UL)) == 1UL << 9
  m = (m + (1UL << 9)) >> 10
  if tie {
    m = m & 0xfffffffffffffffeUL
  }
  if m == 0UL {
    pe = 0
  }
  ((ps.to_uint64() << 63) + (pe.to_uint64() << 52) + m).reinterpret_as_double()
}

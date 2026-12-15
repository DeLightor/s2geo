// Copyright 2010, 2011 The Go Authors. All rights reserved.
// BSD-3-Clause license: see LICENSE-GO.
// Adapted from Go math/sin.go and math/sincos.go (Go 1.27.5)
// for finite inputs in [-pi, pi].
// The original approximation and coefficients derive from the Cephes Math
// Library, Copyright 1984, 1987, 1989, 1992, 2000 Stephen L. Moshier;
// its readme permits free use without support or guarantee.

///|
/// Evaluates Go's bounded-angle sine/cosine approximation in a fixed order.
/// Inputs are radians from checked LatLng degrees, hence finite and <= pi.
fn go_trig(x : Double, cosine : Bool) -> Double {
  let sin_coeff = [
    1.58962301576546568060e-10, -2.50507477628578072866e-8, 2.75573136213857245213e-6,
    -1.98412698295895385996e-4, 8.33333333332211858878e-3, -1.66666666666666307295e-1,
  ]
  let cos_coeff = [
    -1.13585365213876817300e-11, 2.08757008419747316778e-9, -2.75573141792967388112e-7,
    2.48015872888517045348e-5, -1.38888888888730564116e-3, 4.16666666666665929218e-2,
  ]
  if !cosine && x == 0.0 {
    return x
  }
  let mut sign = !cosine && x < 0.0
  let xx = x.abs()
  let mut j = (xx * (4.0 / 3.141592653589793)).to_int()
  let mut y = j.to_double()
  if (j & 1) == 1 {
    j = j + 1
    y = y + 1.0
  }
  j = j & 7
  let z1 = go_fma(-y, 7.85398125648498535156e-1, xx)
  let z2 = go_fma(-y, 3.77489470793079817668e-8, z1)
  let z = go_fma(-y, 2.69515142907905952645e-15, z2)
  if j > 3 {
    j = j - 4
    sign = !sign
  }
  if cosine && j > 1 {
    sign = !sign
  }
  let zz = z * z
  let mut sp = sin_coeff[0]
  let mut cp = cos_coeff[0]
  for k in 1..<6 {
    sp = go_fma(sp, zz, sin_coeff[k])
    cp = go_fma(cp, zz, cos_coeff[k])
  }
  let sin_poly = go_fma(z * zz, sp, z)
  let cos_poly = go_fma(zz * zz, cp, go_fma(-0.5, zz, 1.0))
  let sin_branch = j == 1 || j == 2
  let result = if cosine {
    if sin_branch {
      sin_poly
    } else {
      cos_poly
    }
  } else if sin_branch {
    cos_poly
  } else {
    sin_poly
  }
  if sign {
    -result
  } else {
    result
  }
}

///|
// Compute both values using the same reduction and polynomial evaluation.
fn go_sincos(x : Double) -> (Double, Double) {
  let sin_coeff = [
    1.58962301576546568060e-10, -2.50507477628578072866e-8, 2.75573136213857245213e-6,
    -1.98412698295895385996e-4, 8.33333333332211858878e-3, -1.66666666666666307295e-1,
  ]
  let cos_coeff = [
    -1.13585365213876817300e-11, 2.08757008419747316778e-9, -2.75573141792967388112e-7,
    2.48015872888517045348e-5, -1.38888888888730564116e-3, 4.16666666666665929218e-2,
  ]
  let xx = x.abs()
  let mut j = (xx * (4.0 / 3.141592653589793)).to_int()
  let mut y = j.to_double()
  if (j & 1) == 1 {
    j = j + 1
    y = y + 1.0
  }
  j = j & 7
  let z1 = go_fma(-y, 7.85398125648498535156e-1, xx)
  let z2 = go_fma(-y, 3.77489470793079817668e-8, z1)
  let z = go_fma(-y, 2.69515142907905952645e-15, z2)
  let upper = j > 3
  if upper {
    j = j - 4
  }
  let zz = z * z
  let mut sp = sin_coeff[0]
  let mut cp = cos_coeff[0]
  for k in 1..<6 {
    sp = go_fma(sp, zz, sin_coeff[k])
    cp = go_fma(cp, zz, cos_coeff[k])
  }
  let sin_poly = go_fma(z * zz, sp, z)
  let cos_poly = go_fma(zz * zz, cp, go_fma(-0.5, zz, 1.0))
  let sin_branch = j == 1 || j == 2
  let sine = if sin_branch { cos_poly } else { sin_poly }
  let cosine = if sin_branch { sin_poly } else { cos_poly }
  let sin_sign = (x < 0.0) != upper
  let cos_sign = upper != (j > 1)
  (
    if x == 0.0 {
      x
    } else if sin_sign {
      -sine
    } else {
      sine
    },
    if cos_sign {
      -cosine
    } else {
      cosine
    },
  )
}

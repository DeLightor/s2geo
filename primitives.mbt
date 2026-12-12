// Copyright 2026 The s2geo Authors.
// Portions based on github.com/golang/geo/{s1,r1}/interval.go and s1/angle.go,
// Copyright 2014 Google Inc. Licensed under the Apache License, Version 2.0.
// Rewritten in MoonBit with finite-value validation.

///|
fn finite(value : Double) -> Bool {
  !value.is_nan() && !value.is_inf()
}

///|
#derive(Eq, Debug)
pub struct Angle {
  value : Double
}

///|
pub fn Angle::from_radians(value : Double) -> Result[Angle, S2Error] {
  if !finite(value) {
    Err(NonFinite)
  } else {
    Ok({ value, })
  }
}

///|
pub fn Angle::from_degrees(value : Double) -> Result[Angle, S2Error] {
  if !finite(value) {
    Err(NonFinite)
  } else {
    Ok({ value: value * (3.141592653589793 / 180.0), })
  }
}

///|
pub fn Angle::radians(self : Angle) -> Double {
  self.value
}

///|
pub fn Angle::degrees(self : Angle) -> Double {
  self.value / (3.141592653589793 / 180.0)
}

///|
#derive(Eq, Debug)
pub struct R1Interval {
  lo : Double
  hi : Double
}

///|
pub fn R1Interval::from_endpoints(
  lo : Double,
  hi : Double,
) -> Result[R1Interval, S2Error] {
  if !finite(lo) || !finite(hi) {
    Err(NonFinite)
  } else {
    Ok({ lo, hi, })
  }
}

///|
pub fn R1Interval::empty() -> R1Interval {
  { lo: 1.0, hi: 0.0, }
}

///|
pub fn R1Interval::is_empty(self : R1Interval) -> Bool {
  self.lo > self.hi
}

///|
pub fn R1Interval::contains(
  self : R1Interval,
  p : Double,
) -> Result[Bool, S2Error] {
  if !finite(p) {
    Err(NonFinite)
  } else {
    Ok(self.lo <= p && p <= self.hi)
  }
}

///|
pub fn R1Interval::intersects(self : R1Interval, other : R1Interval) -> Bool {
  !self.is_empty() &&
  !other.is_empty() &&
  self.lo <= other.hi &&
  other.lo <= self.hi
}

///|
pub fn R1Interval::lo(self : R1Interval) -> Double {
  self.lo
}

///|
pub fn R1Interval::hi(self : R1Interval) -> Double {
  self.hi
}

///|
#derive(Eq, Debug)
pub struct S1Interval {
  lo : Double
  hi : Double
}

///|
pub fn S1Interval::from_endpoints(
  lo : Double,
  hi : Double,
) -> Result[S1Interval, S2Error] {
  let pi = 3.141592653589793
  if !finite(lo) || !finite(hi) {
    return Err(NonFinite)
  }
  if lo.abs() > pi || hi.abs() > pi {
    return Err(InvalidInterval)
  }
  Ok({
    lo: if lo == -pi && hi != pi {
      pi
    } else {
      lo
    },
    hi: if hi == -pi && lo != pi {
      pi
    } else {
      hi
    },
  })
}

///|
pub fn S1Interval::empty() -> S1Interval {
  { lo: 3.141592653589793, hi: -3.141592653589793, }
}

///|
pub fn S1Interval::full() -> S1Interval {
  { lo: -3.141592653589793, hi: 3.141592653589793, }
}

///|
pub fn S1Interval::is_empty(self : S1Interval) -> Bool {
  self.lo == 3.141592653589793 && self.hi == -3.141592653589793
}

///|
pub fn S1Interval::is_full(self : S1Interval) -> Bool {
  self.lo == -3.141592653589793 && self.hi == 3.141592653589793
}

///|
pub fn S1Interval::is_inverted(self : S1Interval) -> Bool {
  self.lo > self.hi
}

///|
pub fn S1Interval::contains(
  self : S1Interval,
  p : Double,
) -> Result[Bool, S2Error] {
  let pi = 3.141592653589793
  if !finite(p) {
    return Err(NonFinite)
  }
  if p.abs() > pi {
    return Err(InvalidInterval)
  }
  let p = if p == -pi { pi } else { p }
  if self.is_inverted() {
    Ok(!self.is_empty() && (p >= self.lo || p <= self.hi))
  } else {
    Ok(p >= self.lo && p <= self.hi)
  }
}

///|
pub fn S1Interval::intersects(self : S1Interval, other : S1Interval) -> Bool {
  if self.is_empty() || other.is_empty() {
    return false
  }
  if self.is_inverted() {
    return other.is_inverted() || other.lo <= self.hi || other.hi >= self.lo
  }
  if other.is_inverted() {
    return other.lo <= self.hi || other.hi >= self.lo
  }
  other.lo <= self.hi && other.hi >= self.lo
}

///|
pub fn S1Interval::lo(self : S1Interval) -> Double {
  self.lo
}

///|
pub fn S1Interval::hi(self : S1Interval) -> Double {
  self.hi
}

///|
/// Constructs a finite, nonnegative angle for quantities such as a search radius.
pub fn Angle::from_nonnegative_radians(
  value : Double,
) -> Result[Angle, S2Error] {
  if !finite(value) {
    Err(NonFinite)
  } else if value < 0.0 {
    Err(InvalidInterval)
  } else {
    Ok({ value, })
  }
}

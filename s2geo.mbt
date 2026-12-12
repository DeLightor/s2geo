///|
/// M0 scaffold sanity helper for 64-bit S2 face sentinel bit layout.
/// Replaced and expanded by full S2 core modules in M1-M4.
pub fn face_sentinel(face : Int32) -> UInt64 {
  (face.to_uint64() << 61) | (1UL << 60)
}

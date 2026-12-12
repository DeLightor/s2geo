///|
test "m0 scaffold face sentinel layout" {
  assert_eq(@s2geo.face_sentinel(0), 0x1000000000000000UL)
  assert_eq(@s2geo.face_sentinel(5), 0xb000000000000000UL)
}

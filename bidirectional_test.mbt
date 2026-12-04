///|
test "bidirectional mode reports only the broken direction for additive optional fields" {
  let json =
    #|{"mode":"both","source":{"fields":{"id":{"type":"int","required":true}}},"target":{"fields":{"id":{"type":"int","required":true},"alias":{"type":"string"}}}}
  let (result, passed) = @contract.execute(@contract.parse_json(json))
  assert_false(passed)
  guard result is Object(out) &&
    out.get("source_to_target") is Some(Object(forward)) &&
    out.get("target_to_source") is Some(Object(reverse)) else {
    fail("expected independent directional results")
  }
  assert_eq(forward.get("compatible"), Some(Json::boolean(true)))
  assert_eq(reverse.get("compatible"), Some(Json::boolean(false)))
}

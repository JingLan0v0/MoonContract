///|
test "record validation rejects bad shape, missing fields and extra fields" {
  let schema_text =
    #|{"fields":{"port":{"type":"int","required":true,"min":1,"max":9},"safe":{"type":"bool"}}}
  let schema = @contract.parse_contract(@contract.parse_json(schema_text))
  assert_eq(
    @contract.validate(schema, @contract.parse_json("{\"port\":9}")).length(),
    0,
  )
  let bad = @contract.parse_json("{\"safe\":8,\"typo\":null}")
  let violations = @contract.validate(schema, bad)
  assert_eq(violations.map(v => v.reason), [
    "required", "value_outside_domain", "unknown_field",
  ])
  assert_eq(
    @contract.validate(schema, @contract.parse_json("{\"port\":1.0}")).length(),
    1,
  )
}

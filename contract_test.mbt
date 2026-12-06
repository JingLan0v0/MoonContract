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

///|
test "enum validation is exact for empty, Unicode and differently cased strings" {
  let raw =
    #|{"fields":{"mode":{"type":"string","required":true,"allowed":["漢字","","Fast","é"]}}}
  let schema = @contract.parse_contract(@contract.parse_json(raw))
  for value in ["漢字", "", "Fast", "é"] {
    assert_true(
      @contract.validate(
        schema,
        Json::object(Map([("mode", Json::string(value))])),
      ).is_empty(),
    )
  }
  for value in ["fast", "漢", "é"] {
    let faults = @contract.validate(
      schema,
      Json::object(Map([("mode", Json::string(value))])),
    )
    assert_eq(faults.map(f => f.reason), ["value_outside_domain"])
  }
}

///|
test "non-nullable flags accept only JSON booleans" {
  let raw =
    #|{"open":false,"fields":{"enabled":{"type":"bool","required":false,"nullable":false}}}
  let schema = @contract.parse_contract(@contract.parse_json(raw))
  for accepted in ["{}", "{\"enabled\":false}", "{\"enabled\":true}"] {
    assert_true(
      @contract.validate(schema, @contract.parse_json(accepted)).is_empty(),
    )
  }
  for invalid in ["null", "0", "1", "\"false\"", "\"true\"", "[]", "{}"] {
    let record = @contract.parse_json("{\"enabled\":" + invalid + "}")
    assert_eq(@contract.validate(schema, record).map(fault => fault.reason), [
      "value_outside_domain",
    ])
  }
  assert_eq(
    @contract.validate(schema, @contract.parse_json("{\"extra\":false}")).map(fault => {
      fault.reason
    }),
    ["unknown_field"],
  )
}

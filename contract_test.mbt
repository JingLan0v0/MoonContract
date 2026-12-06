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

  let duplicate =
    #|{"fields":{"mode":{"type":"string","allowed":["é","🐟","e\u0301","\u00e9"]}}}
  let message = try {
    let _ = @contract.parse_contract(@contract.parse_json(duplicate))
    ""
  } catch {
    @contract.ContractError(message) => message
  }
  assert_eq(
    message, "mode: allowed strings must be unique and at most 128 UTF-16 units",
  )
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

///|
test "closed records with surplus keys preserve diagnostic order" {
  let raw =
    #|{"fields":{"port":{"type":"int","required":true},"enabled":{"type":"bool"},"mode":{"type":"string"},"note":{"type":"string"},"new":{"type":"bool"},"version":{"type":"int"}}}
  let input =
    #|{"unknown":3,"aa":2,"enabled":1,"mode":"safe","note":"note","new":false,"version":4,"z":1}
  let schema = @contract.parse_contract(@contract.parse_json(raw))
  let issues = @contract.validate(schema, @contract.parse_json(input))
  assert_eq(issues.map(fault => (fault.field, fault.reason)), [
    ("port", "required"),
    ("enabled", "value_outside_domain"),
    ("z", "unknown_field"),
    ("aa", "unknown_field"),
    ("unknown", "unknown_field"),
  ])
}

///|
test "integer validation preserves both numeric bounds and original spelling" {
  let raw =
    #|{"fields":{"n":{"type":"int","min":-3,"max":3}}}
  let schema = @contract.parse_contract(@contract.parse_json(raw))
  let cases = [
    (Json::number(-3.0), true),
    (Json::number(3.0), true),
    (Json::number(-0.0, repr="-0"), true),
    (Json::number(2.0, repr="2"), true),
    (Json::number(-0.9), false),
    (Json::number(3.1), false),
    (Json::number(4.0), false),
    (Json::number(2.0, repr="1"), false),
    (Json::number(2.0, repr="2e0"), false),
  ]
  for (value, accepted) in cases {
    let record = Json::object(Map([("n", value)]))
    assert_eq(@contract.validate(schema, record).is_empty(), accepted)
  }
}

///|
test "contract decoding retains diagnostic precedence" {
  let bad_name =
    #|{"fields":{"a":13,"":{"type":"bool"}},"open":1}
  let bad_order =
    #|{"fields":{"aa":13,"z":{"type":"int","max":0,"min":1}},"open":1}
  let bad_key =
    #|{"fields":{"n":{"type":"int","min":0.5,"before":true,"after":false}}}
  let bad_option =
    #|{"fields":{"n":{"type":"bool","nullable":1,"required":0}},"open":1}
  for
    (raw, expected) in [
      (bad_name, "field names must contain 1..64 UTF-16 units"),
      (bad_order, "z: minimum exceeds maximum"),
      (bad_key, "n: unknown key before"),
      (bad_option, "n: required must be boolean"),
    ] {
    let message = try {
      let _ = @contract.parse_contract(@contract.parse_json(raw))
      ""
    } catch {
      @contract.ContractError(message) => message
    }
    assert_eq(message, expected)
  }
}

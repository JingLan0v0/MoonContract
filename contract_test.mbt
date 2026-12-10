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

///|
test "sparse open validation skips unknown-field collection and keeps order" {
  let fields : Map[String, Json] = Map([], capacity=64)
  for i in 0..<64 {
    let name = "m" + i.to_string()
    let spec = if i % 16 == 0 {
      Json::object(
        Map([
          ("type", Json::string("int")),
          ("required", Json::boolean(true)),
          ("min", Json::number(1.0)),
          ("max", Json::number(9.0)),
        ]),
      )
    } else {
      Json::object(Map([("type", Json::string("string"))]))
    }
    fields[name] = spec
  }
  let open = @contract.parse_contract(
    Json::object(
      Map([("open", Json::boolean(true)), ("fields", Json::object(fields))]),
    ),
  )
  let accepted = Json::object(
    Map([
      ("m0", Json::number(5.0)),
      ("m16", Json::number(7.0)),
      ("m32", Json::number(3.0)),
      ("m48", Json::number(1.0)),
      ("m1", Json::string("ok")),
      ("meta_a", Json::string("x")),
      ("meta_b", Json::string("y")),
    ]),
  )
  assert_eq(@contract.validate(open, accepted).length(), 0)
  let broken = Json::object(
    Map([
      ("m0", Json::number(0.0)),
      ("m16", Json::number(5.0)),
      ("zz", Json::string("ignored")),
    ]),
  )
  assert_eq(@contract.validate(open, broken).map(v => (v.field, v.reason)), [
    ("m0", "value_outside_domain"),
    ("m32", "required"),
    ("m48", "required"),
  ])
  let closed = @contract.parse_contract(
    Json::object(
      Map([("open", Json::boolean(false)), ("fields", Json::object(fields))]),
    ),
  )
  let surplus = Json::object(
    Map([
      ("m0", Json::number(5.0)),
      ("m16", Json::number(5.0)),
      ("m32", Json::number(5.0)),
      ("m48", Json::number(5.0)),
      ("zeta", Json::string("z")),
      ("alpha", Json::string("a")),
    ]),
  )
  assert_eq(
    sorted_violation_pairs(
      @contract.validate(closed, surplus).map(v => (v.field, v.reason)),
    ),
    sorted_violation_pairs([
      ("zeta", "unknown_field"),
      ("alpha", "unknown_field"),
    ]),
  )
  let mixed = Json::object(
    Map([
      ("m0", Json::number(0.0)),
      ("zzz", Json::string("x")),
      ("aaa", Json::string("y")),
    ]),
  )
  let mixed_actual = @contract.validate(closed, mixed)
  assert_eq(
    sorted_violation_pairs(mixed_actual.map(v => (v.field, v.reason))),
    sorted_violation_pairs([
      ("m0", "value_outside_domain"),
      ("m16", "required"),
      ("m32", "required"),
      ("m48", "required"),
      ("zzz", "unknown_field"),
      ("aaa", "unknown_field"),
    ]),
  )
  let reasons = mixed_actual.map(v => v.reason)
  assert_eq(reasons.length(), 6)
  assert_eq(reasons[4], "unknown_field")
  assert_eq(reasons[5], "unknown_field")
}

///|
fn sorted_violation_pairs(
  pairs : Array[(String, String)],
) -> Array[(String, String)] {
  pairs.sort_by_key(pair => {
    let (field, _) = pair
    field
  })
  pairs
}

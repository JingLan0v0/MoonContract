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
test "late declaration inversions preserve required fields and error priority" {
  let raw =
    #|{"fields":{"x":{"nullable":true,"type":"bool","required":true},"zz":{"type":"bool"},"a":{"max":2,"required":true,"min":0,"type":"int"}}}
  let schema = @contract.parse_contract(@contract.parse_json(raw))
  assert_eq(
    @contract.validate(schema, @contract.parse_json("{}")).map(v => v.field),
    ["a", "x"],
  )
  assert_true(
    @contract.validate(schema, @contract.parse_json("{\"x\":null,\"a\":2}")).is_empty(),
  )
  let bad =
    #|{"fields":{"x":{"type":"other"},"zz":false,"a":{"required":1,"max":0,"unexpected":false,"type":"bool"}}}
  try @contract.parse_contract(@contract.parse_json(bad)) |> ignore catch {
    @contract.ContractError(message) => assert_eq(message, "a: unknown key max")
  } noraise {
    _ => fail("accepted invalid declaration")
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

///|
fn single_value_schema(nullable : Bool) -> @contract.Contract raise {
  let fields : Map[String, Json] = Map([], capacity=64)
  for i in 0..<64 {
    let name = "f" + i.to_string()
    let allowed = Json::array([Json::string("v" + i.to_string())])
    let spec = if nullable {
      Json::object(
        Map([
          ("type", Json::string("string")),
          ("allowed", allowed),
          ("nullable", Json::boolean(true)),
        ]),
      )
    } else {
      Json::object(
        Map([("type", Json::string("string")), ("allowed", allowed)]),
      )
    }
    fields[name] = spec
  }
  @contract.parse_contract(
    Json::object(Map([("fields", Json::object(fields))])),
  )
}

///|
fn single_value_record(replacement~ : (Int32, Json)? = None) -> Json {
  let fields : Map[String, Json] = Map([], capacity=64)
  for i in 0..<64 {
    let value = match replacement {
      Some((index, raw)) if index == i => raw
      _ => Json::string("v" + i.to_string())
    }
    fields["f" + i.to_string()] = value
  }
  Json::object(fields)
}

///|
test "single-value string enums keep exact text semantics and nullable handling" {
  let schema = single_value_schema(false)
  assert_true(@contract.validate(schema, single_value_record()).is_empty())
  let wrong = @contract.validate(
    schema,
    single_value_record(replacement=Some((37, Json::string("V37")))),
  )
  assert_eq(wrong.map(v => (v.field, v.reason)), [
    ("f37", "value_outside_domain"),
  ])
  let null_schema = single_value_schema(true)
  assert_true(@contract.validate(null_schema, single_value_record()).is_empty())
  let nulls = @contract.validate(
    null_schema,
    single_value_record(replacement=Some((10, Json::null()))),
  )
  assert_true(nulls.is_empty())
  let rejected_null = @contract.validate(
    schema,
    single_value_record(replacement=Some((10, Json::null()))),
  )
  assert_eq(rejected_null.map(v => (v.field, v.reason)), [
    ("f10", "value_outside_domain"),
  ])
}

///|
test "multi-value string enums keep the member lookup semantics" {
  let fields : Map[String, Json] = Map([], capacity=64)
  for i in 0..<64 {
    let name = "f" + i.to_string()
    let allowed : Array[Json] = Array::makei(16, k => {
      Json::string("v" + i.to_string() + "-" + k.to_string())
    })
    fields[name] = Json::object(
      Map([("type", Json::string("string")), ("allowed", Json::array(allowed))]),
    )
  }
  let schema = @contract.parse_contract(
    Json::object(Map([("fields", Json::object(fields))])),
  )
  let record = Json::object(
    Map(
      Array::makei(64, i => {
        ("f" + i.to_string(), Json::string("v" + i.to_string() + "-15"))
      }),
    ),
  )
  assert_true(@contract.validate(schema, record).is_empty())
  let wrong = Json::object(
    Map(
      Array::makei(64, i => {
        ("f" + i.to_string(), Json::string("v" + i.to_string() + "-16"))
      }),
    ),
  )
  assert_eq(@contract.validate(schema, wrong).length(), 64)
}

///|
test "validation and rehearsal own each violation object independently" {
  let raw =
    #|{"mode":"validate","contract":{"fields":{"a":{"type":"bool","required":true}}},"record":{"b":1}}
  let request = @contract.parse_json(raw)
  let (report, passed) = @contract.execute(request)
  assert_false(passed)
  guard report is Object(result) &&
    result["violations"] is Array(items) &&
    items[0] is Object(first) &&
    request is Object(input) else {
    fail("missing violations")
  }
  let expected =
    #|[{"field":"a","reason":"required"},{"field":"b","reason":"unknown_field"}]
  assert_eq(result["violations"].stringify(), expected)
  let schema = @contract.parse_contract(input["contract"])
  let plan = @contract.prepare_rehearsal(
    schema,
    schema,
    @contract.parse_json("{}"),
  )
  let (batch, _) = plan.run([input["record"], input["record"]])
  guard batch is Object(summary) &&
    summary["records"] is Array(rows) &&
    rows[0] is Object(one) &&
    rows[1] is Object(two) &&
    one["details"] is Array(issues) &&
    issues[0] is Object(issue) else {
    fail("missing rehearsal diagnostics")
  }
  first["reason"] = Json::null()
  assert_eq(one["details"].stringify(), expected)
  issue["field"] = Json::null()
  assert_eq(two["details"].stringify(), expected)
  assert_eq(issues[1], items[1])
  let (again, _) = @contract.execute(request)
  guard again is Object(fresh) else { fail("missing report") }
  assert_eq(fresh["violations"].stringify(), expected)
}

///|
test "empty contracts report every extra in field order only when closed" {
  let closed = @contract.parse_contract(@contract.parse_json("{\"fields\":{}}"))
  let opened = @contract.parse_contract(
    @contract.parse_json("{\"fields\":{},\"open\":true}"),
  )
  let row = @contract.parse_json("{\"zz\": [], \"b\":null, \"\":0, \"a\":{}}")
  let problems = @contract.validate(closed, row)
  assert_eq(problems.map(v => (v.field, v.reason)), [
    ("", "unknown_field"),
    ("a", "unknown_field"),
    ("b", "unknown_field"),
    ("zz", "unknown_field"),
  ])
  problems.clear()
  assert_eq(@contract.validate(closed, row).length(), 4)
  assert_true(@contract.validate(opened, row).is_empty())
  for contract in [opened, closed] {
    assert_true(
      @contract.validate(contract, @contract.parse_json("{}")).is_empty(),
    )
    assert_eq(@contract.validate(contract, Json::null()).map(v => v.reason), [
      "record_must_be_object",
    ])
  }
}

///|
test "type-only declarations retain domain defaults and error precedence" {
  let raw = @contract.parse_json(
    (
      #|{"fields":{"n":{"type":"int"},"s":{"type":"string"},"b":{"type":"bool"}}}
    ),
  )
  let schema = @contract.parse_contract(raw)
  guard raw is Object(root) &&
    root["fields"] is Object(fields) &&
    fields["s"] is Object(text) else {
    fail("expected a text field")
  }
  text["required"] = Json::boolean(true)
  for
    sample in [
      "{}", "{\"n\":-1000000,\"s\":\"\",\"b\":false}", "{\"n\":1000000}",
    ] {
    assert_true(
      @contract.validate(schema, @contract.parse_json(sample)).is_empty(),
    )
  }
  for
    sample in [
      "{\"n\":1000001,\"s\":false,\"b\":0}", "{\"n\":-1000001,\"s\":null,\"b\":null}",
      "{\"n\":1.0,\"s\":1,\"b\":\"true\"}",
    ] {
    assert_eq(
      @contract.validate(schema, @contract.parse_json(sample)).map(v => v.field),
      ["b", "n", "s"],
    )
  }
  for
    invalid in ["{}", "{\"type\":true}", "{\"other\":1}", "{\"type\":\"bad\"}"] {
    let message = try {
      let _ = @contract.parse_contract(
        @contract.parse_json("{\"fields\":{\"x\":" + invalid + "},\"open\":0}"),
      )
      ""
    } catch {
      @contract.ContractError(message) => message
    }
    assert_eq(message, "x: unknown field type")
  }
}

///|
test "execute rejects non-whitelisted field type spellings before decoding" {
  let request = @contract.parse_json(
    "{\"mode\":\"compare\",\"source\":{\"fields\":{\"x\":" +
    "{\"type\":\"bad\",\"required\":true}" +
    "}},\"target\":{\"fields\":{\"x\":{\"type\":\"bool\",\"required\":true}}}}",
  )
  let message = try {
    let _ = @contract.execute(request)
    ""
  } catch {
    @contract.ContractError(message) => message
  }
  assert_eq(message, "x: unknown field type")
  for kind in ["text", "number", "boolean", "string ", " int"] {
    let bad = @contract.parse_json(
      "{\"mode\":\"compare\",\"source\":{\"fields\":{\"x\":{\"type\":\"" +
      kind +
      "\",\"required\":true}}},\"target\":{\"fields\":{\"x\":{\"type\":\"bool\",\"required\":true}}}}",
    )
    let message = try {
      let _ = @contract.execute(bad)
      ""
    } catch {
      @contract.ContractError(message) => message
    }
    assert_eq(message, "x: unknown field type")
  }
}

///|
test "reflexive comparisons return independent findings" {
  let c = @contract.parse_contract(
    @contract.parse_json(
      "{\"fields\":{\"x\":{\"type\":\"bool\"}},\"open\":true}",
    ),
  )
  let findings = @contract.compare(c, c)
  assert_true(findings.is_empty())
  findings.push({ field: "x", reason: "test", witness: Json::null(), })
  assert_true(@contract.compare(c, c).is_empty())
}

///|
test "full required records still diagnose missing and unknown names" {
  let schema : Map[String, Json] = Map([])
  let fields : Map[String, Json] = Map([])
  for i in 10..<42 {
    let key = "k" + i.to_string()
    schema[key] = @contract.parse_json("{\"type\":\"bool\",\"required\":true}")
    fields[key] = Json::boolean(true)
  }
  let c = @contract.parse_contract(
    Json::object(Map([("fields", Json::object(schema))])),
  )
  assert_true(@contract.validate(c, Json::object(fields)).is_empty())
  fields.remove("k38")
  fields["k19"] = Json::null()
  fields["other"] = Json::null()
  let issues = @contract.validate(c, Json::object(fields))
  assert_eq(issues.map(v => v.field), ["k19", "k38", "other"])
  assert_eq(issues.map(v => v.reason), [
    "value_outside_domain", "required", "unknown_field",
  ])
}

///|
test "empty record diagnostics stay isolated across validation calls" {
  let fields : Map[String, Json] = Map([])
  for i in 0..<12 {
    fields["k" + i.to_string()] = @contract.parse_json(
      "{\"type\":\"bool\",\"required\":true}",
    )
  }
  let c = @contract.parse_contract(
    Json::object(Map([("fields", Json::object(fields))])),
  )
  let empty = Json::object(Map([]))
  let first = @contract.validate(c, empty)
  first.clear()
  let second = @contract.validate(c, empty)
  assert_eq(second.length(), 12)
  second[0] = { field: "changed", reason: "other", }
  assert_eq(@contract.validate(c, empty)[0].field, "k0")
}

///|
test "descending enum checks its tail and rejects duplicates" {
  let names = ["z", "y", "x", "w", "v", "u", "t", "a"]
  for tail in ["a", "zz", "w"] {
    names[7] = tail
    let declaration = Json::object(
      Map([
        ("type", Json::string("string")),
        ("allowed", Json::array(names.map(s => Json::string(s)))),
      ]),
    )
    let schema = Json::object(
      Map([("fields", Json::object(Map([("k", declaration)])))]),
    )
    let result = Some(@contract.parse_contract(schema)) catch {
      @contract.ContractError(message) => {
        assert_eq(
          message, "k: allowed strings must be unique and at most 128 UTF-16 units",
        )
        None
      }
    }
    if tail == "w" {
      assert_true(result is None)
    } else {
      guard result is Some(contract) else { fail("valid enum") }
      for s in names {
        assert_eq(
          @contract.validate(
            contract,
            Json::object(Map([("k", Json::string(s))])),
          ).length(),
          0,
        )
      }
    }
  }
}

///|
test "closed records report known violations before sorted extra fields" {
  let schema = @contract.parse_contract(
    @contract.parse_json(
      "{\"fields\":{\"k\":{\"type\":\"bool\"},\"e\":{\"type\":\"bool\",\"required\":true}}}",
    ),
  )
  let record = @contract.parse_json("{\"z\":0,\"k\":1,\"x\":2,\"a\":3}")
  let violations = @contract.validate(schema, record)
  assert_eq(violations.map(v => v.field), ["e", "k", "a", "x", "z"])
  assert_eq(violations.map(v => v.reason), [
    "required", "value_outside_domain", "unknown_field", "unknown_field", "unknown_field",
  ])
}

///|
test "sparse open records interleave missing and invalid fields in name order" {
  let fields : Map[String, Json] = Map([])
  for i in 0..<40 {
    fields["k" + (100 + i).to_string()] = Json::object(
      Map([("type", Json::string("bool")), ("required", Json::boolean(i == 10))]),
    )
  }
  let contract = @contract.parse_contract(
    Json::object(
      Map([("fields", Json::object(fields)), ("open", Json::boolean(true))]),
    ),
  )
  let record = @contract.parse_json(
    "{\"k130\":2,\"other\":null,\"k105\":0,\"k103\":false}",
  )
  let errors = @contract.validate(contract, record)
  assert_eq(errors.map(v => v.field), ["k105", "k110", "k130"])
  assert_eq(errors.map(v => v.reason), [
    "value_outside_domain", "required", "value_outside_domain",
  ])
}

///|
test "descending field declarations preserve first error and diagnostic order" {
  for n in [7, 8, 9, 63, 64] {
    let fields : Map[String, Json] = Map([])
    let valid = @contract.parse_json("{\"type\":\"bool\",\"required\":true}")
    let invalid = @contract.parse_json("{\"type\":\"bad\"}")
    for i in 0..<n {
      fields[(100 + n - 1 - i).to_string()] = valid
    }
    let schema = Json::object(Map([("fields", Json::object(fields))]))
    let contract = @contract.parse_contract(schema)
    let missing = @contract.validate(contract, Json::object(Map([])))
    assert_eq(
      missing.map(v => v.field),
      Array::makei(n, i => (100 + i).to_string()),
    )
    fields["103"] = invalid
    fields["101"] = invalid
    let error = try {
      @contract.parse_contract(schema) |> ignore
      ""
    } catch {
      @contract.ContractError(s) => s
    }
    assert_eq(error, "101: unknown field type")
  }
}

///|
test "open partial validation keeps diagnostics sorted after a prefix mismatch" {
  let schema = @contract.parse_contract(
    @contract.parse_json(
      (
        #|{"open":true,"fields":{"a":{"type":"bool"},"b":{"type":"bool"},"c":{"type":"bool"},"d":{"type":"bool"},"e":{"type":"bool"},"f":{"type":"bool"},"g":{"type":"bool"},"h":{"type":"bool"},"i":{"type":"bool"},"j":{"type":"bool","required":true}}}
      ),
    ),
  )
  let input = @contract.parse_json(
    (
      #|{"a":true,"extra":null,"g":1,"b":null}
    ),
  )
  let issues = @contract.validate(schema, input)
  assert_eq(issues.map(v => v.field), ["b", "g", "j"])
  assert_eq(issues.map(v => v.reason), [
    "value_outside_domain", "value_outside_domain", "required",
  ])
}

///|
test "sparse required diagnostics preserve positions and independent results" {
  let fields : Map[String, Json] = Map([])
  let spec = @contract.parse_json("{\"type\":\"bool\",\"required\":true}")
  for i in 0..<64 {
    fields[(100 + i).to_string()] = spec
  }
  for opened in [false, true] {
    let contract = @contract.parse_contract(
      Json::object(
        Map([("fields", Json::object(fields)), ("open", Json::boolean(opened))]),
      ),
    )
    let input = @contract.parse_json("{\"100\":true,\"163\":null}")
    let bad = @contract.validate(contract, input)
    assert_eq(bad.length(), 63)
    assert_eq(bad[62].field, "163")
    assert_eq(bad[62].reason, "value_outside_domain")
    bad.clear()
    let ok = @contract.validate(
      contract,
      @contract.parse_json("{\"163\":true,\"100\":false}"),
    )
    assert_eq(ok.length(), 62)
    assert_eq(ok[0].field, "101")
    assert_eq(ok[61].field, "162")
    let extra = @contract.validate(
      contract,
      @contract.parse_json("{\"z\":true,\"a\":null}"),
    )
    assert_eq(extra[0].field, "100")
    assert_eq(extra[63].reason, "required")
    if opened {
      assert_eq(extra.length(), 64)
    } else {
      assert_eq(extra.length(), 66)
      assert_eq(extra[64].field, "a")
      assert_eq(extra[65].field, "z")
    }
  }
}

///|
test "sparse required two-entry validation reuses slots in both orders" {
  let fields : Map[String, Json] = Map([])
  let spec = @contract.parse_json(
    "{\"type\":\"int\",\"required\":true,\"min\":0,\"max\":1000}",
  )
  for i in 0..<64 {
    fields[(100 + i).to_string()] = spec
  }
  let contract = @contract.parse_contract(
    Json::object(Map([("fields", Json::object(fields))])),
  )
  let rejected = @contract.validate(
    contract,
    @contract.parse_json("{\"163\":2000,\"100\":5}"),
  )
  assert_eq(rejected.length(), 63)
  assert_eq(rejected[0].field, "101")
  assert_eq(rejected[62].field, "163")
  assert_eq(rejected[62].reason, "value_outside_domain")
  let removed = @contract.validate(
    contract,
    @contract.parse_json("{\"163\":5,\"100\":2000}"),
  )
  assert_eq(removed.length(), 63)
  assert_eq(removed[0].field, "100")
  assert_eq(removed[0].reason, "value_outside_domain")
  assert_eq(removed[62].field, "162")
  assert_eq(removed[62].reason, "required")
}

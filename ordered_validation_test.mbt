///|
test "empty records return independent sorted required violations" {
  for opened in [true, false] {
    let fields : Map[String, Json] = Map([])
    let names = Array::makei(64, i => "f" + (100 + i).to_string())
    for i in 0..<64 {
      fields[names[63 - i]] = Json::object(
        Map([
          ("type", Json::string("bool")),
          ("required", Json::boolean(i % 2 == 1)),
        ]),
      )
    }
    let schema = @contract.parse_contract(
      Json::object(
        Map([("open", Json::boolean(opened)), ("fields", Json::object(fields))]),
      ),
    )
    let row = Json::object(Map([]))
    let first = @contract.validate(schema, row)
    assert_eq(
      first.map(x => (x.field, x.reason)),
      Array::makei(32, i => (names[i * 2], "required")),
    )
    first.clear()
    assert_eq(@contract.validate(schema, row).length(), 32)
  }
}

///|
test "wide ordered validation preserves fallback and ordered violations" {
  let fields : Map[String, Json] = Map([])
  let names = Array::makei(32, i => {
    "field" + (if i < 10 { "0" } else { "" }) + i.to_string()
  })
  for name in names {
    fields[name] = Json::object(
      Map([
        ("type", Json::string("int")),
        ("required", Json::boolean(true)),
        ("min", Json::number(0.0)),
      ]),
    )
  }
  let declaration = Json::object(Map([("fields", Json::object(fields))]))
  let schema = @contract.parse_contract(declaration)
  for mismatch in [0, 1, 15, 30, 31] {
    let values : Map[String, Json] = Map([])
    for i, name in names {
      if i != mismatch {
        values[name] = if i == (mismatch + 1) % 32 {
          Json::number(-1.0)
        } else {
          Json::number(1.0)
        }
      }
    }
    values["unknown"] = Json::null()
    let record = Json::object(values)
    let violations = @contract.validate(schema, record)
    let missing : @contract.Violation = {
      field: names[mismatch],
      reason: "required",
    }
    let invalid : @contract.Violation = {
      field: names[(mismatch + 1) % 32],
      reason: "value_outside_domain",
    }
    let expected = [missing, invalid]
    expected.sort_by_key(v => v.field)
    expected.push({ field: "unknown", reason: "unknown_field", })
    assert_eq(
      violations.map(v => (v.field, v.reason)),
      expected.map(v => (v.field, v.reason)),
    )
    assert_eq(
      @contract.validate(schema, record).map(v => (v.field, v.reason)),
      expected.map(v => (v.field, v.reason)),
    )
    assert_eq(values.length(), 32)
  }
  let values : Map[String, Json] = Map([])
  for name in names {
    values[name] = Json::number(1.0)
  }
  assert_true(@contract.validate(schema, Json::object(values)).is_empty())
}

///|
test "validation after optional gaps still checks late keys and new values" {
  let fields : Map[String, Json] = Map([])
  let values : Map[String, Json] = Map([])
  for i in 10..<42 {
    let name = i.to_string()
    fields[name] = Json::object(
      Map([
        ("type", Json::string("bool")),
        ("required", Json::boolean(i % 2 == 0)),
      ]),
    )
    if i % 2 == 0 && i != 14 {
      values[name] = Json::boolean(true)
    }
  }
  values["41"] = Json::boolean(false)
  let schema = @contract.parse_contract(
    Json::object(Map([("fields", Json::object(fields))])),
  )
  let record = Json::object(values)
  assert_eq(@contract.validate(schema, record).map(v => v.field), ["14"])
  values["38"] = Json::null()
  values["14"] = Json::boolean(false)
  values["11"] = Json::null()
  values["00"] = Json::null()
  assert_eq(@contract.validate(schema, record).map(v => (v.field, v.reason)), [
    ("11", "value_outside_domain"),
    ("38", "value_outside_domain"),
    ("00", "unknown_field"),
  ])
}

///|
test "sparse rows interleave valid, invalid and missing fields before extras" {
  let declarations : Map[String, Json] = Map([])
  let required = @contract.parse_json("{\"type\":\"bool\",\"required\":true}")
  for i in 10..<74 {
    declarations["f" + i.to_string()] = required
  }
  let row = @contract.parse_json("{\"f73\":true,\"f11\":null}")
  let extra = @contract.parse_json("{\"zzzz\":0,\"a\":1}")
  for opened in [false, true] {
    let schema = @contract.parse_contract(
      Json::object(
        Map([
          ("fields", Json::object(declarations)),
          ("open", Json::boolean(opened)),
        ]),
      ),
    )
    let expected = [("f10", "required"), ("f11", "value_outside_domain")]
    for i in 12..<73 {
      expected.push(("f" + i.to_string(), "required"))
    }
    assert_eq(
      @contract.validate(schema, row).map(v => (v.field, v.reason)),
      expected,
    )
    let missing = Array::makei(64, i => ("f" + (i + 10).to_string(), "required"))
    assert_eq(
      @contract.validate(schema, @contract.parse_json("{}")).map(v => {
        (v.field, v.reason)
      }),
      missing,
    )
    if !opened {
      missing.push(("a", "unknown_field"))
      missing.push(("zzzz", "unknown_field"))
    }
    assert_eq(
      @contract.validate(schema, extra).map(v => (v.field, v.reason)),
      missing,
    )
  }
}

///|
test "compact ordered records keep sorted faults after key mismatches" {
  for count in [3, 4, 8, 15, 16] {
    let fields : Map[String, Json] = Map([])
    let values : Map[String, Json] = Map([])
    for i in 10..<(10 + count) {
      let name = "profile_" + i.to_string()
      fields[name] = @contract.parse_json(
        "{\"type\":\"bool\",\"required\":true}",
      )
      values[name] = Json::boolean(true)
    }
    let schema = @contract.parse_contract(
      Json::object(Map([("fields", Json::object(fields))])),
    )
    let row = Json::object(values)
    assert_true(@contract.validate(schema, row).is_empty())
    values.remove("profile_11")
    values["profile_10"] = Json::null()
    values["profile_12"] = Json::number(1.0)
    values["00"] = Json::boolean(false)
    assert_eq(@contract.validate(schema, row).map(v => (v.field, v.reason)), [
      ("profile_10", "value_outside_domain"),
      ("profile_11", "required"),
      ("profile_12", "value_outside_domain"),
      ("00", "unknown_field"),
    ])
    values.remove("00")
    values["profile_11"] = Json::boolean(false)
    assert_eq(@contract.validate(schema, row).map(v => v.field), [
      "profile_10", "profile_12",
    ])
  }
}

///|
test "complete optional closed rows validate ordered and mismatched key orders" {
  let fields : Map[String, Json] = Map([])
  let names = Array::makei(64, i => "f" + (i + 100).to_string())
  for name in names {
    fields[name] = Json::object(Map([("type", Json::string("int"))]))
  }
  let schema = @contract.parse_contract(
    Json::object(
      Map([("open", Json::boolean(false)), ("fields", Json::object(fields))]),
    ),
  )
  let ordered : Map[String, Json] = Map([])
  for name in names {
    ordered[name] = Json::number(1.0)
  }
  ordered["f105"] = Json::null()
  ordered["f110"] = Json::string("bad")
  let ordered_row = Json::object(ordered)
  assert_eq(
    @contract.validate(schema, ordered_row).map(v => (v.field, v.reason)),
    [("f105", "value_outside_domain"), ("f110", "value_outside_domain")],
  )
  assert_eq(ordered.length(), 64)
  let values : Map[String, Json] = Map([])
  values["f100"] = Json::number(1.0)
  values["f101"] = Json::number(1.0)
  for j in 0..<62 {
    values[names[63 - j]] = Json::number(1.0)
  }
  values.remove("f163")
  values[names[2]] = Json::null()
  values[names[30]] = Json::string("bad")
  values["zzz"] = Json::boolean(true)
  let row = Json::object(values)
  assert_eq(values.length(), 64)
  assert_eq(@contract.validate(schema, row).map(v => (v.field, v.reason)), [
    ("f102", "value_outside_domain"),
    ("f130", "value_outside_domain"),
    ("zzz", "unknown_field"),
  ])
  values[names[2]] = Json::number(2.0)
  assert_eq(@contract.validate(schema, row).map(v => (v.field, v.reason)), [
    ("f130", "value_outside_domain"),
    ("zzz", "unknown_field"),
  ])
  assert_eq(values.length(), 64)
}

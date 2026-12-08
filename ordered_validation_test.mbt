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

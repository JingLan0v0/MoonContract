///|
fn enum_contract(names : Array[String]) -> Json {
  let fields : Map[String, Json] = Map([], capacity=1)
  fields["mode"] = Json::object(
    Map([
      ("type", Json::string("string")),
      ("required", Json::boolean(true)),
      ("allowed", Json::array(names.map(name => Json::string(name)))),
    ]),
  )
  Json::object(Map([("fields", Json::object(fields))]))
}

///|
fn enum_record(value : String) -> Json {
  Json::object(Map([("mode", Json::string(value))]))
}

///|
test "an out-of-order allowed list accepts exactly its members" {
  let schema = @contract.parse_contract(enum_contract(["m", "a", "z", "d"]))
  for value in ["a", "m", "z", "d"] {
    assert_true(@contract.validate(schema, enum_record(value)).is_empty())
  }
  for value in ["b", "n", "", "aa", "A"] {
    let faults = @contract.validate(schema, enum_record(value))
    assert_eq(faults.map(fault => fault.reason), ["value_outside_domain"])
  }
}

///|
test "short enum lookups stay exact across repeated hits and misses" {
  for names in [["", "🐟"], ["", "🐟", "A"], ["", "🐟", "A", "é"]] {
    let schema = @contract.parse_contract(enum_contract(names))
    for _ in 0..<70 {
      for value in ["", "🐟", "A", "a", "é", "é"] {
        let valid = @contract.validate(schema, enum_record(value)).is_empty()
        assert_eq(valid, names.contains(value))
      }
    }
    assert_eq(
      @contract.validate(schema, @contract.parse_json("{\"mode\":null}")).map(v => {
        v.reason
      }),
      ["value_outside_domain"],
    )
  }
}

///|
test "the longest allowed list resolves both ends and the middle" {
  let names : Array[String] = []
  for i in 0..<32 {
    names.push("v" + (31 - i).to_string())
  }
  let schema = @contract.parse_contract(enum_contract(names))
  for value in ["v0", "v1", "v15", "v30", "v31"] {
    assert_true(@contract.validate(schema, enum_record(value)).is_empty())
  }
  for value in ["v32", "v-1", "V0", "", "v"] {
    let faults = @contract.validate(schema, enum_record(value))
    assert_eq(faults.map(fault => fault.reason), ["value_outside_domain"])
  }
}

///|
test "duplicate allowed values are rejected after canonical ordering" {
  let message = try {
    let _ = @contract.parse_contract(enum_contract(["b", "a", "b"]))
    ""
  } catch {
    @contract.ContractError(message) => message
  }
  assert_eq(
    message, "mode: allowed strings must be unique and at most 128 UTF-16 units",
  )
  let wide_message = try {
    let names : Array[String] = []
    for i in 0..<31 {
      names.push("v" + i.to_string())
    }
    names.push("v7")
    let _ = @contract.parse_contract(enum_contract(names))
    ""
  } catch {
    @contract.ContractError(message) => message
  }
  assert_eq(
    wide_message, "mode: allowed strings must be unique and at most 128 UTF-16 units",
  )
}

///|
test "distinct enum indexes remain independent across the lookup threshold" {
  let left = @contract.parse_contract(enum_contract(["a", "b", "c", "d", "e"]))
  let right = @contract.parse_contract(enum_contract(["a", "b", "c", "d", "f"]))
  for i in 0..<130 {
    let row = enum_record(if i % 2 == 0 { "e" } else { "f" })
    assert_eq(@contract.validate(left, row).is_empty(), i % 2 == 0)
    assert_eq(@contract.validate(right, row).is_empty(), i % 2 != 0)
  }
}

///|
test "repeated lookups agree after the member index is built" {
  let names : Array[String] = []
  for i in 0..<32 {
    names.push("service.account.permission." + (i + 100).to_string())
  }
  let schema = @contract.parse_contract(enum_contract(names))
  for _ in 0..<40 {
    assert_true(
      @contract.validate(schema, enum_record("service.account.permission.105")).is_empty(),
    )
    assert_eq(
      @contract.validate(schema, enum_record("service.account.permission.199")).map(fault => {
          fault.reason
        },
      ),
      ["value_outside_domain"],
    )
  }
}

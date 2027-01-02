///|
test "prepared rehearsal can be reused and retains its validated defaults" {
  let text =
    #|{"mode":"rehearse","source":{"fields":{"seconds":{"type":"int"}}},"target":{"fields":{"ms":{"type":"int","required":true,"max":10000}}},"migration":{"rename":{"seconds":"ms"},"scale":{"seconds":1000},"defaults":{"ms":500}},"records":[{"seconds":3},{}]}
  let input = @contract.parse_json(text)
  guard input is Object(request) &&
    request["records"] is Array(records) &&
    request["migration"] is Object(rules) &&
    rules["defaults"] is Object(defaults) else {
    fail("expected rehearsal fixture")
  }
  let plan = @contract.prepare_rehearsal(
    @contract.parse_contract(request["source"]),
    @contract.parse_contract(request["target"]),
    request["migration"],
  )
  let expected = @contract.execute(input)
  assert_eq(plan.run(records), expected)
  defaults["ms"] = Json::number(999.0)
  rules["scale"] = Json::object(Map([]))
  assert_eq(plan.run(records), expected)
  let rejected = plan.run([@contract.parse_json("{\"seconds\":11}")])
  assert_false(rejected.1)
  let (summary, passed) = plan.run(records, diagnostics=true)
  assert_true(passed)
  guard summary is Object(report) &&
    report["records"] is Array(rows) &&
    rows[0] is Object(record) else {
    fail("expected record diagnostics")
  }
  assert_eq(record["details"], Json::null())
  for invalid in [[], Array::make(257, Json::null())] {
    try plan.run(invalid) |> ignore catch {
      @contract.ContractError(message) =>
        assert_eq(message, "rehearsal requires 1..256 records")
    } noraise {
      _ => fail("out-of-range batch accepted")
    }
  }
}

///|
test "a rehearsal preview owns its nested JSON values" {
  let raw =
    #|{"metadata":{"rules":[{"label":"original"},2.500,[true]]}}
  let schema = @contract.parse_contract(
    @contract.parse_json("{\"open\":true,\"fields\":{}}"),
  )
  let input = @contract.parse_json(raw)
  let expected = @contract.parse_json(raw)
  for value in [input, expected] {
    guard value is Object(row) && row["metadata"] is Object(metadata) else {
      fail("expected nested metadata")
    }
    for i in 0..<32 {
      metadata["setting_" + i.to_string()] = Json::number(i.to_double())
    }
  }
  let plan = @contract.prepare_rehearsal(
    schema,
    schema,
    @contract.parse_json("{}"),
  )
  let (report, ready) = plan.run([input, input])
  assert_true(ready)
  guard report is Object(batch) &&
    batch["records"] is Array(rows) &&
    rows[0] is Object(first) &&
    rows[1] is Object(second) &&
    first["details"] is Object(preview) &&
    preview["metadata"] is Object(metadata) &&
    metadata["rules"] is Array(rules) &&
    rules[0] is Object(rule) &&
    rules[2] is Array(nested) else {
    fail("expected nested preview values")
  }
  assert_eq(rules[1].stringify(), "2.500")
  rule["label"] = Json::string("preview")
  rules[1] = Json::null()
  nested[0] = Json::boolean(false)
  rules.push(Json::null())
  preview["local_only"] = Json::boolean(true)
  assert_eq(input, expected)
  assert_eq(second["details"], expected)
  guard input is Object(record) &&
    record["metadata"] is Object(source) &&
    source["rules"] is Array(source_rules) &&
    source_rules[0] is Object(source_rule) else {
    fail("expected original nested values")
  }
  source_rule["label"] = Json::string("edited input")
  assert_eq(rule["label"], Json::string("preview"))
  assert_eq(second["details"], expected)
}

///|
test "integer conversion relies on validated source values" {
  let raw =
    #|{"mode":"rehearse","source":{"fields":{"ms":{"type":"int","nullable":true}}},"target":{"fields":{"seconds":{"type":"int","nullable":true,"max":8}}},"migration":{"rename":{"ms":"seconds"},"divide":{"ms":100}},"records":[{"ms":-300},{"ms":-0},{"ms":null},{"ms":-299},{"ms":900},{"ms":300.0},{"ms":3e2},{}]}
  let (result, ready) = @contract.execute(@contract.parse_json(raw))
  assert_false(ready)
  guard result is Object(summary) && summary["records"] is Array(rows) else {
    fail("expected rehearsal records")
  }
  let outcomes = [
    "ready", "ready", "ready", "inexact_division", "target_rejected", "source_rejected",
    "source_rejected", "ready",
  ]
  assert_eq(rows.length(), outcomes.length())
  for i, row in rows {
    guard row is Object(fields) else { fail("expected a rehearsal record") }
    assert_eq(fields["outcome"], Json::string(outcomes[i]))
  }
  guard rows[0] is Object(negative) &&
    rows[1] is Object(zero) &&
    rows[2] is Object(nullable) &&
    rows[7] is Object(missing) else {
    fail("expected successful rehearsal records")
  }
  assert_eq(negative["details"], @contract.parse_json("{\"seconds\":-3}"))
  assert_eq(zero["details"], @contract.parse_json("{\"seconds\":0}"))
  assert_eq(nullable["details"], @contract.parse_json("{\"seconds\":null}"))
  assert_eq(missing["details"], @contract.parse_json("{}"))
}

///|
test "complete closed records reuse names in the same report order" {
  let raw =
    #|{"fields":{"aa":{"type":"int"},"b":{"type":"int"},"é":{"type":"int"},"漢字":{"type":"int"}}}
  let schema = @contract.parse_contract(@contract.parse_json(raw))
  let plan = @contract.prepare_rehearsal(
    schema,
    schema,
    @contract.parse_json("{}"),
  )
  let rows = [
    "{\"漢字\":8,\"é\":3,\"aa\":6,\"b\":2}", "{\"漢字\":8,\"aa\":6,\"b\":2}",
    "{\"漢字\":8,\"aa\":6,\"b\":2,\"extra\":4}",
  ].map(raw => try! @contract.parse_json(raw))
  let (result, ready) = plan.run(rows)
  assert_false(ready)
  guard result is Object(summary) &&
    summary["records"] is Array(found) &&
    found[0] is Object(complete) &&
    found[1] is Object(partial) &&
    found[2] is Object(rejected) else {
    fail("expected complete, partial, and rejected records")
  }
  assert_eq(
    complete["details"].stringify(),
    "{\"b\":2,\"é\":3,\"aa\":6,\"漢字\":8}",
  )
  assert_eq(partial["details"].stringify(), "{\"b\":2,\"aa\":6,\"漢字\":8}")
  assert_eq(rejected["outcome"], Json::string("source_rejected"))
}

///|
test "complete closed migration copies flagged fields in source order" {
  let names = Array::makei(16, i => {
    if i < 10 {
      "f0" + i.to_string()
    } else {
      "f" + i.to_string()
    }
  })
  let fields : Map[String, Json] = Map([])
  let field = Json::object(Map([("type", Json::string("string"))]))
  for name in names {
    fields[name] = field
  }
  let source = @contract.parse_contract(
    Json::object(Map([("fields", Json::object(fields))])),
  )
  let target = @contract.parse_contract(
    @contract.parse_json(
      "{\"open\":true,\"fields\":{\"g01\":{\"type\":\"string\"}}}",
    ),
  )
  let plan = @contract.prepare_rehearsal(
    source,
    target,
    @contract.parse_json("{\"rename\":{\"f01\":\"g01\"},\"drop\":[\"f02\"]}"),
  )
  let values : Map[String, Json] = Map([])
  for i in 0..<names.length() {
    let index = names.length() - 1 - i
    let suffix = if index < 10 {
      "0" + index.to_string()
    } else {
      index.to_string()
    }
    values[names[index]] = Json::string("v" + suffix)
  }
  let (result, ready) = plan.run([Json::object(values)])
  assert_true(ready)
  guard result is Object(report) &&
    report["records"] is Array(found) &&
    found[0] is Object(entry) &&
    entry["details"] is Object(details) else {
    fail("expected one complete migrated preview")
  }
  let expected : Array[String] = []
  for name in names {
    if name == "f01" {
      expected.push("g01")
    } else if name != "f02" {
      expected.push(name)
    }
  }
  assert_eq(details.keys().to_array(), expected)
  for i, name in names {
    let suffix = if i < 10 { "0" + i.to_string() } else { i.to_string() }
    if name == "f01" {
      assert_eq(details["g01"], Json::string("v" + suffix))
    } else if name != "f02" {
      assert_eq(details[name], Json::string("v" + suffix))
    }
  }
}

///|
test "closed-source projection preserves open-target failures" {
  let source =
    #|{"fields":{"a":{"type":"int"},"b":{"type":"int"},"ms":{"type":"int"},"keep":{"type":"bool"},"padding":{"type":"bool"}}}
  let target =
    #|{"open":true,"fields":{"zone":{"type":"int"},"secs":{"type":"int","max":4},"on":{"type":"bool","required":true},"absent":{"type":"int","required":true},"future1":{"type":"int"},"future2":{"type":"int"},"future3":{"type":"int"}}}
  let migration =
    #|{"rename":{"a":"zone","b":"zone","ms":"secs"},"merge_equal_renames":true,"divide":{"ms":100},"defaults":{"on":true}}
  let plan = @contract.prepare_rehearsal(
    @contract.parse_contract(@contract.parse_json(source)),
    @contract.parse_contract(@contract.parse_json(target)),
    @contract.parse_json(migration),
  )
  let records = [
    "{\"a\":1,\"b\":2,\"ms\":400,\"keep\":true,\"padding\":false}", "{\"a\":1,\"b\":1,\"ms\":199,\"keep\":true,\"padding\":false}",
    "{\"a\":1,\"b\":1,\"ms\":500,\"keep\":true,\"padding\":false}", "{\"a\":1,\"b\":1,\"ms\":400}",
  ].map(raw => try! @contract.parse_json(raw))
  let (report, ready) = plan.run(records, diagnostics=true)
  assert_false(ready)
  assert_eq(plan.run(records), (report, ready))
  let expected =
    #|{"ready":false,"passed":0,"total":4,"records":[{"index":0,"outcome":"rename_collision","details":"zone"},{"index":1,"outcome":"inexact_division","details":"secs"},{"index":2,"outcome":"target_rejected","details":[{"field":"secs","reason":"value_outside_domain"},{"field":"absent","reason":"required"}]},{"index":3,"outcome":"target_rejected","details":[{"field":"absent","reason":"required"}]}]}
  assert_eq(report, @contract.parse_json(expected))
}

///|
test "prepared target checks keep changed rows and undeclared input fields" {
  let source_text =
    #|{"open":true,"fields":{
    #|"grade":{"type":"int","max":10},"mode":{"type":"string","nullable":true},
    #|"steps":{"type":"int","max":10}}}
  let target_text =
    #|{"open":true,"fields":{
    #|"grade":{"type":"int","max":2},"mode":{"type":"string"},
    #|"steps":{"type":"int","max":10},"extra":{"type":"bool"},
    #|"ready":{"type":"bool","required":true}}}
  let plan = @contract.prepare_rehearsal(
    @contract.parse_contract(@contract.parse_json(source_text)),
    @contract.parse_contract(@contract.parse_json(target_text)),
    @contract.parse_json("{\"scale\":{\"steps\":2}}"),
  )
  let records = [
    "{\"grade\":1,\"mode\":\"ok\",\"ready\":true,\"opaque\":{\"z\":2.500}}", "{\"grade\":7,\"mode\":null,\"extra\":\"bad\"}",
    "{\"ready\":true,\"steps\":6}", "{\"ready\":true,\"steps\":3}", "{\"ready\":true,\"steps\":\"bad\"}",
  ].map(text => try! @contract.parse_json(text))
  for diagnostics in [true, false] {
    let (result, ready) = plan.run(records, diagnostics~)
    assert_false(ready)
    guard result is Object(report) &&
      report["records"] is Array(rows) &&
      rows[0] is Object(unchanged) &&
      rows[1] is Object(new_failures) &&
      rows[2] is Object(converted_failure) &&
      rows[3] is Object(converted) &&
      rows[4] is Object(old_failure) else {
      fail("expected five migration rows")
    }
    assert_eq(unchanged["outcome"], Json::string("ready"))
    assert_eq(new_failures["outcome"], Json::string("target_rejected"))
    let errors =
      #|[{"field":"mode","reason":"value_outside_domain"},
      #|{"field":"extra","reason":"value_outside_domain"},
      #|{"field":"grade","reason":"value_outside_domain"},
      #|{"field":"ready","reason":"required"}]
    assert_eq(new_failures["details"], @contract.parse_json(errors))
    assert_eq(converted_failure["outcome"], Json::string("target_rejected"))
    let changed_error =
      #|[{"field":"steps","reason":"value_outside_domain"}]
    assert_eq(converted_failure["details"], @contract.parse_json(changed_error))
    assert_eq(converted["outcome"], Json::string("ready"))
    assert_eq(old_failure["outcome"], Json::string("source_rejected"))
    if diagnostics {
      assert_eq(unchanged["details"], Json::null())
      assert_eq(converted["details"], Json::null())
    } else {
      assert_eq(unchanged["details"], records[0])
      assert_eq(
        converted["details"],
        @contract.parse_json("{\"ready\":true,\"steps\":6}"),
      )
    }
  }
}

///|
test "wide closed previews preserve key order and own their fields" {
  let names = [
    "a", "b", "é", "aa", "zz", "漢字", "🐟", "f00", "f01", "f02", "f03", "f04",
    "f05", "f06", "f07", "f08", "f09", "f10",
  ]
  let number = @contract.parse_json("{\"type\":\"int\"}")
  let declaration = Json::object(
    Map([("fields", Json::object(Map(names.map(name => (name, number)))))]),
  )
  let schema = @contract.parse_contract(declaration)
  let plan = @contract.prepare_rehearsal(schema, schema, Json::object(Map([])))
  let entries = names.map(name => (name, Json::number(3.0)))
  let ordered = Json::object(Map(entries))
  let reverse = Json::object(Map(entries.rev()))
  let large : Map[String, Json] = Map([], capacity=1024)
  for name in names {
    large[name] = Json::number(3.0)
  }
  let (out, ready) = plan.run([ordered, ordered, reverse, Json::object(large)])
  assert_true(ready)
  guard out is Object(summary) &&
    summary["records"] is Array(rows) &&
    ordered is Object(input) &&
    rows[0] is Object(first) &&
    first["details"] is Object(preview) &&
    rows[1] is Object(second) &&
    rows[2] is Object(third) &&
    rows[3] is Object(fourth) &&
    fourth["details"] is Object(compact) else {
    fail("expected four complete previews")
  }
  let serialized = ordered.stringify()
  assert_eq(preview.keys().to_array(), names)
  assert_eq(third["details"].stringify(), serialized)
  assert_eq(fourth["details"].stringify(), serialized)
  assert_true(compact.capacity() < large.capacity())
  preview["a"] = Json::number(5.0)
  assert_eq(input["a"], Json::number(3.0))
  assert_eq(second["details"].stringify(), serialized)
}

///|
test "prepared remaps retain validated entries after the caller edits the rules" {
  let schema = @contract.parse_contract(
    @contract.parse_json("{\"fields\":{\"mode\":{\"type\":\"string\"}}}"),
  )
  for count in [1, 4, 16, 32] {
    let choices : Map[String, Json] = Map([])
    for i in 0..<count {
      choices["old-" + i.to_string()] = Json::string("new-" + i.to_string())
    }
    let remaps = Map([("mode", Json::object(choices))])
    let rules = Json::object(Map([("remap", Json::object(remaps))]))
    let plan = @contract.prepare_rehearsal(schema, schema, rules)
    let data = [@contract.parse_json("{\"mode\":\"old-0\"}")]
    let expected = plan.run(data)
    choices["old-0"] = Json::string("caller change")
    remaps["mode"] = Json::object(Map([]))
    assert_eq(plan.run(data), expected)
    assert_true(expected.1)
  }
}

///|
test "string remap validation keeps domain checks and sparse choices isolated" {
  let open_schema = @contract.parse_contract(
    @contract.parse_json("{\"fields\":{\"mode\":{\"type\":\"string\"}}}"),
  )
  let open_plan = @contract.prepare_rehearsal(
    open_schema,
    open_schema,
    @contract.parse_json("{\"remap\":{\"mode\":{\"old\":\"new\"}}}"),
  )
  let (open_report, open_ready) = open_plan.run([
    @contract.parse_json("{\"mode\":\"old\"}"),
  ])
  assert_true(open_ready)
  guard open_report is Object(summary) &&
    summary["records"] is Array(rows) &&
    rows[0] is Object(row) &&
    row["details"] is Object(details) else {
    fail("expected open string remap preview")
  }
  assert_eq(details["mode"], Json::string("new"))
  let source = @contract.parse_contract(
    @contract.parse_json(
      "{\"fields\":{\"mode\":{\"type\":\"string\",\"allowed\":[\"only\",\"two\"]}}}",
    ),
  )
  let target = @contract.parse_contract(
    @contract.parse_json(
      "{\"fields\":{\"mode\":{\"type\":\"string\",\"nullable\":true,\"allowed\":[\"one\"]}}}",
    ),
  )
  let plan = @contract.prepare_rehearsal(
    source,
    target,
    @contract.parse_json(
      "{\"remap\":{\"mode\":{\"only\":\"one\",\"two\":null}}}",
    ),
  )
  let (report, ready) = plan.run(
    [@contract.parse_json("{\"mode\":\"two\"}")],
    diagnostics=false,
  )
  assert_true(ready)
  guard report is Object(summary) &&
    summary["records"] is Array(rows) &&
    rows[0] is Object(row) &&
    row["details"] is Object(details) else {
    fail("expected enumerated string remap preview")
  }
  assert_eq(details["mode"], Json::null())
  for
    (bad, expected) in [
      (
        "{\"remap\":{\"mode\":{\"three\":\"one\"}}}", "remap key must be a valid source choice: mode",
      ),
      (
        "{\"remap\":{\"mode\":{\"only\":\"bad\"}}}", "remap value must be a valid target choice: mode",
      ),
    ] {
    try
      @contract.prepare_rehearsal(source, target, @contract.parse_json(bad))
      |> ignore
    catch {
      @contract.ContractError(message) => assert_eq(message, expected)
    } noraise {
      _ => fail("invalid remap accepted")
    }
  }
  let int_schema = @contract.parse_contract(
    @contract.parse_json("{\"fields\":{\"count\":{\"type\":\"int\"}}}"),
  )
  try
    @contract.prepare_rehearsal(
      int_schema,
      int_schema,
      @contract.parse_json("{\"remap\":{\"count\":{\"1\":\"2\"}}}"),
    )
    |> ignore
  catch {
    @contract.ContractError(message) =>
      assert_eq(message, "remap key must be a valid source choice: count")
  } noraise {
    _ => fail("integer remap key accepted")
  }
  let sparse : Map[String, Json] = Map([], capacity=65536)
  for i in 0..<8 {
    sparse["old-" + i.to_string()] = Json::string("new-" + i.to_string())
  }
  let sparse_plan = @contract.prepare_rehearsal(
    open_schema,
    open_schema,
    Json::object(
      Map([("remap", Json::object(Map([("mode", Json::object(sparse))])))]),
    ),
  )
  let records = [@contract.parse_json("{\"mode\":\"old-3\"}")]
  let expected = sparse_plan.run(records)
  sparse["old-3"] = Json::string("caller change")
  assert_eq(sparse_plan.run(records), expected)
  assert_true(expected.1)
}

///|
test "open wide batch reuses sorted names without caching values" {
  let mut text = "{\"mode\":\"rehearse\",\"source\":{\"open\":true,\"fields\":{\"id\":{\"type\":\"int\"}}},\"target\":{\"open\":true,\"fields\":{\"new_id\":{\"type\":\"int\",\"required\":true,\"min\":0,\"max\":1000000}}},\"migration\":{\"rename\":{\"id\":\"new_id\"}},\"records\":["
  for r in 0..<8 {
    if r > 0 {
      text += ","
    }
    text += "{\"id\":" + r.to_string()
    for i in 0..<40 {
      text += ",\"m" + i.to_string() + "\":" + (r * 100 + i).to_string()
    }
    text += "}"
  }
  text += "]}"
  let (report, passed) = @contract.execute(@contract.parse_json(text))
  assert_true(passed)
  guard report is Object(summary) && summary["records"] is Array(rows) else {
    fail("expected report records")
  }
  assert_eq(rows.length(), 8)
  for r in 0..<8 {
    guard rows[r] is Object(entry) && entry["details"] is Object(details) else {
      fail("expected details object")
    }
    assert_eq(details["new_id"], Json::number(r.to_double()))
    assert_eq(details["m0"], Json::number((r * 100).to_double()))
    assert_eq(details["m39"], Json::number((r * 100 + 39).to_double()))
    let keys = details.keys().to_array()
    assert_eq(keys[0], "new_id")
    assert_eq(keys[keys.length() - 1], "m39")
  }
}

///|
test "open wide batch to closed target reuses sorted names without caching values" {
  let source = @contract.parse_contract(
    @contract.parse_json(
      "{\"open\":true,\"fields\":{\"id\":{\"type\":\"int\"}}}",
    ),
  )
  let mut target_text = "{\"open\":false,\"fields\":{\"new_id\":{\"type\":\"int\"}"
  for i in 0..<40 {
    target_text = target_text + ",\"m" + i.to_string() + "\":{\"type\":\"int\"}"
  }
  target_text = target_text + "}}"
  let target = @contract.parse_contract(@contract.parse_json(target_text))
  let plan = @contract.prepare_rehearsal(
    source,
    target,
    @contract.parse_json("{\"rename\":{\"id\":\"new_id\"}}"),
  )
  let records : Array[Json] = []
  for r in 0..<8 {
    let fields : Map[String, Json] = Map([], capacity=41)
    fields["id"] = Json::number(r.to_double())
    for i in 0..<40 {
      fields["m" + i.to_string()] = Json::number((r * 100 + i).to_double())
    }
    records.push(Json::object(fields))
  }
  let (report, passed) = plan.run(records)
  assert_true(passed)
  guard report is Object(summary) && summary["records"] is Array(rows) else {
    fail("expected open to closed report records")
  }
  assert_eq(rows.length(), 8)
  for r in 0..<8 {
    guard rows[r] is Object(entry) && entry["details"] is Object(details) else {
      fail("expected open to closed details object")
    }
    let (single, single_passed) = plan.run([records[r]])
    assert_true(single_passed)
    guard single is Object(single_summary) &&
      single_summary["records"] is Array(single_rows) &&
      single_rows[0] is Object(single_entry) &&
      single_entry["details"] is Object(single_details) else {
      fail("expected single open to closed details object")
    }
    assert_eq(
      Json::object(details).stringify(),
      Json::object(single_details).stringify(),
    )
    assert_eq(details["new_id"], Json::number(r.to_double()))
    assert_eq(details["m39"], Json::number((r * 100 + 39).to_double()))
  }
  guard records[0] is Object(first_fields) else {
    fail("expected first record fields")
  }
  first_fields["m0"] = Json::number(999.0)
  let (mutated, mutated_passed) = plan.run(records)
  assert_true(mutated_passed)
  guard mutated is Object(mutated_summary) &&
    mutated_summary["records"] is Array(mutated_rows) &&
    mutated_rows[0] is Object(mutated_entry) &&
    mutated_entry["details"] is Object(mutated_details) else {
    fail("expected mutated open to closed details object")
  }
  assert_eq(mutated_details["m0"], Json::number(999.0))
  guard records[1] is Object(second_fields) else {
    fail("expected second record fields")
  }
  second_fields.remove("m0")
  second_fields["m0"] = Json::number(100.0)
  let (reordered, reordered_passed) = plan.run(records)
  assert_true(reordered_passed)
  guard reordered is Object(reordered_summary) &&
    reordered_summary["records"] is Array(reordered_rows) &&
    reordered_rows[1] is Object(reordered_entry) &&
    reordered_entry["details"] is Object(reordered_details) else {
    fail("expected reordered open to closed details object")
  }
  let (single, single_passed) = plan.run([records[1]])
  assert_true(single_passed)
  guard single is Object(single_summary) &&
    single_summary["records"] is Array(single_rows) &&
    single_rows[0] is Object(single_entry) &&
    single_entry["details"] is Object(single_details) else {
    fail("expected single reordered details object")
  }
  assert_eq(
    Json::object(reordered_details).stringify(),
    Json::object(single_details).stringify(),
  )
}

///|
test "changed key order or key set falls back permanently and stays correct" {
  let mut text = "{\"mode\":\"rehearse\",\"source\":{\"open\":true,\"fields\":{\"id\":{\"type\":\"int\"}}},\"target\":{\"open\":true,\"fields\":{\"new_id\":{\"type\":\"int\",\"required\":true}}},\"migration\":{\"rename\":{\"id\":\"new_id\"}},\"records\":["
  for r in 0..<8 {
    if r > 0 {
      text += ","
    }
    text += "{\"id\":" + r.to_string()
    if r == 1 {
      for i in 0..<40 {
        text += ",\"m" +
          (39 - i).to_string() +
          "\":" +
          (r * 100 + i).to_string()
      }
    } else {
      for i in 0..<40 {
        text += ",\"m" + i.to_string() + "\":" + (r * 100 + i).to_string()
      }
    }
    text += "}"
  }
  text += "]}"
  let (report, passed) = @contract.execute(@contract.parse_json(text))
  assert_true(passed)
  guard report is Object(summary) && summary["records"] is Array(rows) else {
    fail("expected report records")
  }
  for r in 0..<8 {
    guard rows[r] is Object(entry) && entry["details"] is Object(details) else {
      fail("expected details object")
    }
    assert_eq(details["new_id"], Json::number(r.to_double()))
    let keys = details.keys().to_array()
    assert_eq(keys[0], "new_id")
    assert_eq(keys[keys.length() - 1], "m39")
  }
}

///|
test "interleaved rejection and rename collision keep batch behaviour" {
  let source = "{\"mode\":\"rehearse\",\"source\":{\"open\":true,\"fields\":{\"id\":{\"type\":\"int\"}}},\"target\":{\"open\":true,\"fields\":{\"new_id\":{\"type\":\"int\",\"required\":true}}},\"migration\":{\"rename\":{\"id\":\"new_id\"}},\"records\":[{\"id\":1},{\"id\":\"x\"},{\"id\":2}]}"
  let (report, passed) = @contract.execute(@contract.parse_json(source))
  assert_false(passed)
  guard report is Object(summary) && summary["records"] is Array(rows) else {
    fail("expected report records")
  }
  guard rows[1] is Object(rejected) && rejected["outcome"] is String(reason) else {
    fail("expected rejected row")
  }
  assert_eq(reason, "source_rejected")
  for index in [0, 2] {
    guard rows[index] is Object(entry) &&
      entry["outcome"] is String(outcome) &&
      entry["details"] is Object(details) else {
      fail("expected ready row")
    }
    assert_eq(outcome, "ready")
    assert_eq(
      details["new_id"],
      Json::number(if index == 0 { 1.0 } else { 2.0 }),
    )
  }
  let collision = "{\"mode\":\"rehearse\",\"source\":{\"fields\":{\"a\":{\"type\":\"int\"},\"b\":{\"type\":\"int\"}}},\"target\":{\"fields\":{\"c\":{\"type\":\"int\"}}},\"migration\":{\"rename\":{\"a\":\"c\",\"b\":\"c\"},\"merge_equal_renames\":true},\"records\":[{\"a\":1,\"b\":2}]}"
  let (collisionReport, collisionPassed) = @contract.execute(
    @contract.parse_json(collision),
  )
  assert_false(collisionPassed)
  guard collisionReport is Object(reportObject) &&
    reportObject["records"] is Array(collisionRows) &&
    collisionRows[0] is Object(collisionRow) &&
    collisionRow["outcome"] is String(collisionOutcome) else {
    fail("expected collision row")
  }
  assert_eq(collisionOutcome, "rename_collision")
}

///|
test "preview copies stay detached and the next run reads mutated input" {
  let mut text = "{\"mode\":\"rehearse\",\"source\":{\"open\":true,\"fields\":{\"id\":{\"type\":\"int\"}}},\"target\":{\"open\":true,\"fields\":{\"new_id\":{\"type\":\"int\"}}},\"migration\":{\"rename\":{\"id\":\"new_id\"}},\"records\":[{\"id\":0,\"m0\":{\"k\":[1,2]}"
  for i in 1..<40 {
    text += ",\"m" + i.to_string() + "\":0"
  }
  text += "}]}"
  let input = @contract.parse_json(text)
  let (first, firstPassed) = @contract.execute(input)
  assert_true(firstPassed)
  guard input is Object(request) &&
    request["records"] is Array(records) &&
    records[0] is Object(record) &&
    record["m0"] is Object(nested) &&
    nested["k"] is Array(values) else {
    fail("expected nested input")
  }
  values[0] = Json::number(9.0)
  guard first is Object(summary) &&
    summary["records"] is Array(rows) &&
    rows[0] is Object(entry) &&
    entry["details"] is Object(details) &&
    details["m0"] is Object(preview) &&
    preview["k"] is Array(copied) else {
    fail("expected nested preview")
  }
  assert_eq(copied[0], Json::number(1.0))
  let (second, secondPassed) = @contract.execute(input)
  assert_true(secondPassed)
  guard second is Object(summary2) &&
    summary2["records"] is Array(rows2) &&
    rows2[0] is Object(entry2) &&
    entry2["details"] is Object(details2) &&
    details2["m0"] is Object(preview2) &&
    preview2["k"] is Array(copied2) else {
    fail("expected second preview")
  }
  assert_eq(copied2[0], Json::number(9.0))
}

///|
test "same length and first key but changed tail key still falls back" {
  let mut text = "{\"mode\":\"rehearse\",\"source\":{\"open\":true,\"fields\":{\"id\":{\"type\":\"int\"}}},\"target\":{\"open\":true,\"fields\":{\"new_id\":{\"type\":\"int\",\"required\":true}}},\"migration\":{\"rename\":{\"id\":\"new_id\"}},\"records\":["
  for r in 0..<8 {
    if r > 0 {
      text += ","
    }
    text += "{\"id\":" + r.to_string()
    for i in 0..<39 {
      text += ",\"m" + i.to_string() + "\":" + (r * 100 + i).to_string()
    }
    if r == 1 {
      text += ",\"tail_z\":" + (r * 100 + 39).to_string()
    } else {
      text += ",\"m39\":" + (r * 100 + 39).to_string()
    }
    text += "}"
  }
  text += "]}"
  let (report, passed) = @contract.execute(@contract.parse_json(text))
  assert_true(passed)
  guard report is Object(summary) && summary["records"] is Array(rows) else {
    fail("expected report records")
  }
  for r in 0..<8 {
    guard rows[r] is Object(entry) && entry["details"] is Object(details) else {
      fail("expected details object")
    }
    assert_eq(details["new_id"], Json::number(r.to_double()))
    assert_eq(details["m0"], Json::number((r * 100).to_double()))
    let keys = details.keys().to_array()
    assert_eq(keys[0], "new_id")
  }
}

///|
test "reused rehearsal reads mutated wide records instead of cached values" {
  let mut text = "{\"mode\":\"rehearse\",\"source\":{\"open\":true,\"fields\":{\"id\":{\"type\":\"int\"}}},\"target\":{\"open\":true,\"fields\":{\"new_id\":{\"type\":\"int\"}}},\"migration\":{\"rename\":{\"id\":\"new_id\"}},\"records\":["
  for r in 0..<8 {
    if r > 0 {
      text += ","
    }
    text += "{\"id\":" +
      r.to_string() +
      ",\"m0\":{\"k\":[" +
      r.to_string() +
      "]}"
    for i in 1..<40 {
      text += ",\"m" + i.to_string() + "\":" + (r * 100 + i).to_string()
    }
    text += "}"
  }
  text += "]}"
  let input = @contract.parse_json(text)
  guard input is Object(request) &&
    request["source"] is Object(_) &&
    request["target"] is Object(_) &&
    request["migration"] is Object(_) &&
    request["records"] is Array(records) else {
    fail("expected rehearsal fixture")
  }
  let plan = @contract.prepare_rehearsal(
    @contract.parse_contract(request["source"]),
    @contract.parse_contract(request["target"]),
    request["migration"],
  )
  let (first, firstPassed) = plan.run(records)
  assert_true(firstPassed)
  guard records[0] is Object(record) &&
    record["m0"] is Object(nested) &&
    nested["k"] is Array(values) else {
    fail("expected nested wide record")
  }
  values[0] = Json::number(7.0)
  let (second, secondPassed) = plan.run(records)
  assert_true(secondPassed)
  guard first is Object(firstSummary) &&
    firstSummary["records"] is Array(firstRows) &&
    firstRows[0] is Object(firstEntry) &&
    firstEntry["details"] is Object(firstDetails) &&
    firstDetails["m0"] is Object(firstPreview) &&
    firstPreview["k"] is Array(firstCopied) else {
    fail("expected first preview")
  }
  guard second is Object(secondSummary) &&
    secondSummary["records"] is Array(secondRows) &&
    secondRows[0] is Object(secondEntry) &&
    secondEntry["details"] is Object(secondDetails) &&
    secondDetails["m0"] is Object(secondPreview) &&
    secondPreview["k"] is Array(secondCopied) else {
    fail("expected second preview")
  }
  assert_eq(firstCopied[0], Json::number(0.0))
  assert_eq(secondCopied[0], Json::number(7.0))
}

///|
test "a cyclic preview value fails with a contract error" {
  let schema = @contract.parse_contract(
    @contract.parse_json("{\"open\":true,\"fields\":{}}"),
  )
  let plan = @contract.prepare_rehearsal(
    schema,
    schema,
    @contract.parse_json("{}"),
  )
  let items : Array[Json] = []
  let value = Json::array(items)
  items.push(value)
  let record = Json::object(Map([("payload", value)]))
  try plan.run([record]) |> ignore catch {
    @contract.ContractError(message) => assert_true(message.contains("cyclic"))
  } noraise {
    _ => fail("cyclic array preview accepted")
  }
}

///|
test "a self referential object preview fails with a contract error" {
  let schema = @contract.parse_contract(
    @contract.parse_json("{\"open\":true,\"fields\":{}}"),
  )
  let plan = @contract.prepare_rehearsal(
    schema,
    schema,
    @contract.parse_json("{}"),
  )
  let fields : Map[String, Json] = Map([])
  let value = Json::object(fields)
  fields["self"] = value
  let record = Json::object(Map([("payload", value)]))
  try plan.run([record]) |> ignore catch {
    @contract.ContractError(message) => assert_true(message.contains("cyclic"))
  } noraise {
    _ => fail("cyclic object preview accepted")
  }
}

///|
test "a mutual object and array preview cycle fails with a contract error" {
  let schema = @contract.parse_contract(
    @contract.parse_json("{\"open\":true,\"fields\":{}}"),
  )
  let plan = @contract.prepare_rehearsal(
    schema,
    schema,
    @contract.parse_json("{}"),
  )
  let items : Array[Json] = []
  let fields : Map[String, Json] = Map([])
  let object = Json::object(fields)
  let array = Json::array(items)
  fields["items"] = array
  items.push(object)
  let record = Json::object(Map([("payload", object)]))
  try plan.run([record]) |> ignore catch {
    @contract.ContractError(message) => assert_true(message.contains("cyclic"))
  } noraise {
    _ => fail("mutual preview cycle accepted")
  }
}

///|
test "a shared preview value is copied independently at each occurrence" {
  let schema = @contract.parse_contract(
    @contract.parse_json("{\"open\":true,\"fields\":{}}"),
  )
  let plan = @contract.prepare_rehearsal(
    schema,
    schema,
    @contract.parse_json("{}"),
  )
  let shared = Json::object(Map([("k", Json::number(1.0))]))
  let record = Json::object(Map([("a", shared), ("b", shared)]))
  let (report, ready) = plan.run([record])
  assert_true(ready)
  guard report is Object(batch) &&
    batch["records"] is Array(rows) &&
    rows[0] is Object(entry) &&
    entry["details"] is Object(details) &&
    details["a"] is Object(first) &&
    details["b"] is Object(second) else {
    fail("expected shared preview values")
  }
  first["k"] = Json::number(2.0)
  assert_eq(second["k"], Json::number(1.0))
  guard shared is Object(source) else { fail("expected shared source") }
  assert_eq(source["k"], Json::number(1.0))
}

///|
test "diagnostics preview skips value copies and accepts a cycle" {
  let schema = @contract.parse_contract(
    @contract.parse_json("{\"open\":true,\"fields\":{}}"),
  )
  let plan = @contract.prepare_rehearsal(
    schema,
    schema,
    @contract.parse_json("{}"),
  )
  let items : Array[Json] = []
  let value = Json::array(items)
  items.push(value)
  let record = Json::object(Map([("payload", value)]))
  let (report, ready) = plan.run([record], diagnostics=true)
  assert_true(ready)
  guard report is Object(batch) &&
    batch["records"] is Array(rows) &&
    rows[0] is Object(entry) else {
    fail("expected diagnostics record")
  }
  assert_eq(entry["details"], Json::null())
}

///|
test "a cyclic value dropped by the target is not copied" {
  let source = @contract.parse_contract(
    @contract.parse_json("{\"open\":true,\"fields\":{}}"),
  )
  let target = @contract.parse_contract(
    @contract.parse_json("{\"open\":false,\"fields\":{}}"),
  )
  let plan = @contract.prepare_rehearsal(
    source,
    target,
    @contract.parse_json("{\"drop\":[\"payload\"]}"),
  )
  let items : Array[Json] = []
  let value = Json::array(items)
  items.push(value)
  let record = Json::object(Map([("payload", value)]))
  let (report, ready) = plan.run([record])
  assert_true(ready)
  guard report is Object(batch) &&
    batch["records"] is Array(rows) &&
    rows[0] is Object(entry) &&
    entry["details"] is Object(details) else {
    fail("expected dropped value preview")
  }
  assert_true(details.is_empty())
}

///|
test "shared DAG across records is copied per record" {
  let schema = @contract.parse_contract(
    @contract.parse_json("{\"open\":true,\"fields\":{}}"),
  )
  let plan = @contract.prepare_rehearsal(
    schema,
    schema,
    @contract.parse_json("{}"),
  )
  let shared = Json::object(Map([("k", Json::number(1.0))]))
  let first = Json::object(Map([("a", shared)]))
  let second = Json::object(Map([("a", shared)]))
  let (report, ready) = plan.run([first, second])
  assert_true(ready)
  guard report is Object(batch) &&
    batch["records"] is Array(rows) &&
    rows[0] is Object(entry0) &&
    rows[1] is Object(entry1) &&
    entry0["details"] is Object(details0) &&
    entry1["details"] is Object(details1) &&
    details0["a"] is Object(copied0) &&
    details1["a"] is Object(copied1) else {
    fail("expected shared preview across records")
  }
  copied0["k"] = Json::number(2.0)
  assert_eq(copied1["k"], Json::number(1.0))
  guard shared is Object(source) else { fail("expected shared source") }
  assert_eq(source["k"], Json::number(1.0))
}

///|
test "a sparse wide preview map does not inherit its capacity" {
  let schema = @contract.parse_contract(
    @contract.parse_json("{\"open\":true,\"fields\":{}}"),
  )
  let plan = @contract.prepare_rehearsal(
    schema,
    schema,
    @contract.parse_json("{}"),
  )
  let sparse : Map[String, Json] = Map([], capacity=65536)
  sparse["first"] = Json::number(1.0)
  sparse["second"] = Json::object(Map([("leaf", Json::number(2.0))]))
  let record = Json::object(Map([("payload", Json::object(sparse))]))
  let (report, ready) = plan.run([record])
  assert_true(ready)
  guard report is Object(batch) &&
    batch["records"] is Array(rows) &&
    rows[0] is Object(entry) &&
    entry["details"] is Object(details) &&
    details["payload"] is Object(preview) &&
    preview["second"] is Object(leaf) else {
    fail("expected sparse preview")
  }
  assert_eq(preview.keys().to_array(), ["first", "second"])
  assert_true(preview.capacity() < 65536)
  assert_eq(preview["first"], Json::number(1.0))
  assert_eq(leaf["leaf"], Json::number(2.0))
  assert_eq(sparse["first"], Json::number(1.0))
  preview["first"] = Json::number(9.0)
  assert_eq(sparse["first"], Json::number(1.0))
}

///|
test "cyclic arrays are rejected across cycle lengths and prefix depths" {
  let schema = @contract.parse_contract(
    @contract.parse_json("{\"open\":true,\"fields\":{}}"),
  )
  let plan = @contract.prepare_rehearsal(
    schema,
    schema,
    @contract.parse_json("{}"),
  )
  for length in [1, 2, 3, 7, 16, 31, 65] {
    for prefix in [0, 1, 8, 64, 257] {
      let ring : Array[Array[Json]] = []
      for _ in 0..<length {
        ring.push([])
      }
      for i in 0..<length {
        ring[i].push(Json::array(ring[(i + 1) % length]))
      }
      ring[0].push(Json::array(ring[if length == 1 { 0 } else { 1 }]))
      let mut root : Json = Json::array(ring[0])
      for _ in 0..<prefix {
        let outer : Array[Json] = [root]
        root = Json::array(outer)
      }
      let record = Json::object(Map([("payload", root)]))
      try plan.run([record]) |> ignore catch {
        @contract.ContractError(message) =>
          assert_true(message.contains("cyclic"))
      } noraise {
        _ => fail("cyclic array preview accepted")
      }
    }
  }
}

///|
test "finite prefix chains keep shared DAG previews independent" {
  let schema = @contract.parse_contract(
    @contract.parse_json("{\"open\":true,\"fields\":{}}"),
  )
  let plan = @contract.prepare_rehearsal(
    schema,
    schema,
    @contract.parse_json("{}"),
  )
  let shared : Array[Json] = [Json::number(1.0)]
  let inner : Array[Json] = [Json::array(shared), Json::array(shared)]
  let mut root : Json = Json::array(inner)
  for _ in 0..<64 {
    let outer : Array[Json] = [root]
    root = Json::array(outer)
  }
  let record = Json::object(Map([("payload", root)]))
  let snapshot = record.stringify()
  let (report, ready) = plan.run([record])
  assert_true(ready)
  guard report is Object(batch) &&
    batch["records"] is Array(rows) &&
    rows[0] is Object(entry) &&
    entry["details"] is Object(details) else {
    fail("expected finite preview")
  }
  let mut node = details["payload"]
  for _ in 0..<64 {
    guard node is Array(chain) && chain.length() == 1 else {
      fail("expected prefix chain")
    }
    node = chain[0]
  }
  guard node is Array(pair) &&
    pair[0] is Array(first) &&
    pair[1] is Array(second) else {
    fail("expected shared pair")
  }
  first[0] = Json::number(9.0)
  assert_eq(second[0], Json::number(1.0))
  assert_eq(shared[0], Json::number(1.0))
  assert_eq(record.stringify(), snapshot)
}

///|
test "a small sparse preview map keeps scalar and nested fields independent" {
  let schema = @contract.parse_contract(
    @contract.parse_json("{\"open\":true,\"fields\":{}}"),
  )
  let plan = @contract.prepare_rehearsal(
    schema,
    schema,
    @contract.parse_json("{}"),
  )
  let source : Map[String, Json] = Map([], capacity=8)
  source["first"] = Json::number(1.0)
  source["second"] = Json::object(Map([("leaf", Json::number(2.0))]))
  let record = Json::object(Map([("payload", Json::object(source))]))
  let (report, ready) = plan.run([record])
  assert_true(ready)
  guard report is Object(batch) &&
    batch["records"] is Array(rows) &&
    rows[0] is Object(entry) &&
    entry["details"] is Object(details) &&
    details["payload"] is Object(preview) &&
    preview["second"] is Object(leaf) else {
    fail("expected small sparse preview")
  }
  assert_eq(preview.keys().to_array(), ["first", "second"])
  assert_eq(preview["first"], Json::number(1.0))
  assert_eq(leaf["leaf"], Json::number(2.0))
  preview["first"] = Json::number(9.0)
  leaf["leaf"] = Json::number(7.0)
  assert_eq(source["first"], Json::number(1.0))
  assert_eq(source["second"], Json::object(Map([("leaf", Json::number(2.0))])))
}

///|
test "empty preview containers are independent across occurrences" {
  let schema = @contract.parse_contract(
    @contract.parse_json("{\"open\":true,\"fields\":{}}"),
  )
  let plan = @contract.prepare_rehearsal(
    schema,
    schema,
    @contract.parse_json("{}"),
  )
  let empty_array : Array[Json] = []
  let empty_map : Map[String, Json] = Map([])
  let record = Json::object(
    Map([
      ("a", Json::array(empty_array)),
      ("a2", Json::array(empty_array)),
      ("m", Json::object(empty_map)),
      ("m2", Json::object(empty_map)),
      ("n", Json::number(1.0)),
    ]),
  )
  let snapshot = record.stringify()
  let (report, ready) = plan.run([record, record])
  assert_true(ready)
  guard report is Object(batch) &&
    batch["records"] is Array(rows) &&
    rows[0] is Object(first) &&
    rows[1] is Object(second) &&
    first["details"] is Object(first_details) &&
    second["details"] is Object(second_details) &&
    first_details["a"] is Array(first_array) &&
    first_details["a2"] is Array(first_array2) &&
    first_details["m"] is Object(first_map) &&
    first_details["m2"] is Object(first_map2) &&
    second_details["a"] is Array(second_array) &&
    second_details["m"] is Object(second_map) else {
    fail("expected empty preview containers")
  }
  assert_eq(first_array.length(), 0)
  assert_eq(first_array2.length(), 0)
  assert_eq(first_map.length(), 0)
  assert_eq(first_map2.length(), 0)
  assert_true(first_map.capacity() < 16)
  assert_true(first_map2.capacity() < 16)
  first_array.push(Json::number(9.0))
  first_map["x"] = Json::number(9.0)
  assert_eq(first_array2.length(), 0)
  assert_eq(first_map2.length(), 0)
  assert_eq(second_array.length(), 0)
  assert_eq(second_map.length(), 0)
  assert_eq(empty_array.length(), 0)
  assert_eq(empty_map.length(), 0)
  assert_eq(record.stringify(), snapshot)
}

///|
test "batch name cache notices a trailing key change and stays correct" {
  let schema = @contract.parse_contract(
    @contract.parse_json("{\"open\":true,\"fields\":{}}"),
  )
  let plan = @contract.prepare_rehearsal(
    schema,
    schema,
    @contract.parse_json("{}"),
  )
  let records : Array[Json] = []
  for r in 0..<8 {
    let fields : Map[String, Json] = Map([])
    for i in 0..<40 {
      fields["m" + i.to_string()] = Json::number((r * 100 + i).to_double())
    }
    records.push(Json::object(fields))
  }
  let (first, first_ready) = plan.run(records)
  assert_true(first_ready)
  guard first is Object(batch) &&
    batch["records"] is Array(rows) &&
    rows[0] is Object(entry) &&
    entry["details"] is Object(details) else {
    fail("expected first preview")
  }
  assert_eq(details["m0"], Json::number(0.0))
  assert_eq(details["m39"], Json::number(39.0))
  guard records[0] is Object(fields) else { fail("expected record fields") }
  fields.remove("m39")
  fields["zz"] = Json::number(999.0)
  let (second, second_ready) = plan.run(records)
  assert_true(second_ready)
  guard second is Object(second_batch) &&
    second_batch["records"] is Array(second_rows) &&
    second_rows[0] is Object(second_entry) &&
    second_entry["details"] is Object(second_details) else {
    fail("expected second preview")
  }
  assert_eq(second_details["zz"], Json::number(999.0))
  assert_eq(second_details["m38"], Json::number(38.0))
  assert_false(second_details.contains("m39"))
  guard records[7] is Object(last_fields) else {
    fail("expected record fields")
  }
  last_fields["extra"] = Json::number(7.0)
  let (third, third_ready) = plan.run(records)
  assert_true(third_ready)
  guard third is Object(third_batch) &&
    third_batch["records"] is Array(third_rows) &&
    third_rows[7] is Object(third_entry) &&
    third_entry["details"] is Object(third_details) else {
    fail("expected third preview")
  }
  assert_eq(third_details["extra"], Json::number(7.0))
  assert_eq(third_details["m0"], Json::number(700.0))
}

///|
test "prepared rehearsal owns its null replacement values" {
  let text =
    #|{"mode":"rehearse","source":{"open":true,"fields":{"value":{"type":"int","nullable":true}}},"target":{"open":true,"fields":{"result":{"type":"int"},"flag":{"type":"bool"}}},"migration":{"rename":{"value":"result"},"replace_null":{"result":7},"defaults":{"flag":true}},"records":[{"value":null}]}
  let input = @contract.parse_json(text)
  guard input is Object(request) &&
    request["records"] is Array(records) &&
    request["migration"] is Object(rules) &&
    rules["replace_null"] is Object(replacements) else {
    fail("expected rehearsal ownership fixture")
  }
  let plan = @contract.prepare_rehearsal(
    @contract.parse_contract(request["source"]),
    @contract.parse_contract(request["target"]),
    request["migration"],
  )
  let expected = @contract.execute(input)
  assert_eq(plan.run(records), expected)
  replacements["result"] = Json::number(99.0)
  replacements["unused"] = Json::number(5.0)
  assert_eq(plan.run(records), expected)
  replacements.remove("result")
  assert_eq(plan.run(records), expected)
  replacements.remove("unused")
  replacements["result"] = Json::number(11.0)
  let second_plan = @contract.prepare_rehearsal(
    @contract.parse_contract(request["source"]),
    @contract.parse_contract(request["target"]),
    request["migration"],
  )
  let updated = @contract.execute(input)
  assert_false(updated == expected)
  assert_eq(second_plan.run(records), updated)
}

///|
test "sparse migration copy patches ordered wide records without aliasing" {
  let source = @contract.parse_contract(
    @contract.parse_json(
      "{\"open\":true,\"fields\":{\"a\":{\"type\":\"int\"},\"b\":{\"type\":\"int\"},\"mode\":{\"type\":\"string\"},\"note\":{\"type\":\"int\",\"nullable\":true}}}",
    ),
  )
  let target = @contract.parse_contract(
    @contract.parse_json(
      "{\"open\":true,\"fields\":{\"a\":{\"type\":\"int\"},\"b\":{\"type\":\"int\"},\"mode\":{\"type\":\"string\"},\"note\":{\"type\":\"int\",\"nullable\":true},\"flag\":{\"type\":\"bool\"}}}",
    ),
  )
  let plan = @contract.prepare_rehearsal(
    source,
    target,
    @contract.parse_json(
      "{\"scale\":{\"a\":2},\"divide\":{\"b\":2},\"remap\":{\"mode\":{\"old\":\"new\"}},\"replace_null\":{\"note\":7},\"defaults\":{\"flag\":true}}",
    ),
  )
  let mut text = "{\"a\":4,\"b\":8,\"m0\":{\"leaf\":1}"
  for i in 1..<60 {
    text += ",\"m" + i.to_string() + "\":" + i.to_string()
  }
  text += ",\"mode\":\"old\",\"note\":null}"
  let record = @contract.parse_json(text)
  let (report, ready) = plan.run([record])
  assert_true(ready)
  guard report is Object(batch) &&
    batch["records"] is Array(rows) &&
    rows[0] is Object(row) &&
    row["details"] is Object(preview) else {
    fail("expected sparse migration preview")
  }
  let expected : Array[String] = ["a", "b"]
  for i in 0..<60 {
    expected.push("m" + i.to_string())
  }
  expected.push("mode")
  expected.push("note")
  expected.push("flag")
  assert_eq(preview.keys().to_array(), expected)
  assert_eq(preview["a"], Json::number(8.0))
  assert_eq(preview["b"], Json::number(4.0))
  assert_eq(preview["mode"], Json::string("new"))
  assert_eq(preview["note"], Json::number(7.0))
  assert_eq(preview["flag"], Json::boolean(true))
  guard record is Object(original) &&
    original["m0"] is Object(source_nested) &&
    preview["m0"] is Object(preview_nested) else {
    fail("expected nested migration values")
  }
  assert_eq(original["a"], Json::number(4.0))
  assert_eq(original["b"], Json::number(8.0))
  assert_eq(original["mode"], Json::string("old"))
  assert_eq(original["note"], Json::null())
  assert_false(original.contains("flag"))
  assert_eq(source_nested["leaf"], Json::number(1.0))
  preview_nested["leaf"] = Json::number(99.0)
  assert_eq(source_nested["leaf"], Json::number(1.0))
}

///|
test "sparse migration reports the first inexact field in sorted order" {
  let source = @contract.parse_contract(
    @contract.parse_json(
      "{\"open\":true,\"fields\":{\"aa\":{\"type\":\"int\"},\"zz\":{\"type\":\"int\"}}}",
    ),
  )
  let target = @contract.parse_contract(
    @contract.parse_json(
      "{\"open\":true,\"fields\":{\"aa\":{\"type\":\"int\"},\"zz\":{\"type\":\"int\"}}}",
    ),
  )
  let plan = @contract.prepare_rehearsal(
    source,
    target,
    @contract.parse_json("{\"divide\":{\"zz\":2,\"aa\":2}}"),
  )
  let record = @contract.parse_json(
    "{\"aa\":1,\"bb\":2,\"cc\":3,\"dd\":4,\"ee\":5,\"zz\":3}",
  )
  let (report, ready) = plan.run([record])
  assert_false(ready)
  guard report is Object(batch) &&
    batch["records"] is Array(rows) &&
    rows[0] is Object(row) else {
    fail("expected inexact migration report")
  }
  assert_eq(row["outcome"], Json::string("inexact_division"))
  assert_eq(row["details"], Json::string("aa"))
}

///|
test "sparse migration keeps the capacity gate on top-level maps" {
  let source = @contract.parse_contract(
    @contract.parse_json(
      "{\"open\":true,\"fields\":{\"a\":{\"type\":\"int\"},\"b\":{\"type\":\"int\"}}}",
    ),
  )
  let target = @contract.parse_contract(
    @contract.parse_json(
      "{\"fields\":{\"a\":{\"type\":\"int\"},\"b\":{\"type\":\"int\"}}}",
    ),
  )
  let plan = @contract.prepare_rehearsal(
    source,
    target,
    @contract.parse_json("{\"scale\":{\"a\":2}}"),
  )
  let sparse : Map[String, Json] = Map([], capacity=65536)
  sparse["a"] = Json::number(1.0)
  sparse["b"] = Json::number(10.0)
  let record = Json::object(sparse)
  let (report, ready) = plan.run([record])
  assert_true(ready)
  guard report is Object(batch) &&
    batch["records"] is Array(rows) &&
    rows[0] is Object(row) &&
    row["details"] is Object(preview) else {
    fail("expected capacity-gated preview")
  }
  assert_eq(preview.keys().to_array(), ["a", "b"])
  assert_true(preview.capacity() < 65536)
  assert_eq(preview["a"], Json::number(2.0))
  assert_eq(preview["b"], Json::number(10.0))
  assert_true(sparse.capacity() >= 65536)
}

///|
test "sparse migration preserves preview order for unsorted input keys" {
  let source = @contract.parse_contract(
    @contract.parse_json(
      "{\"open\":true,\"fields\":{\"aa\":{\"type\":\"int\"}}}",
    ),
  )
  let target = @contract.parse_contract(
    @contract.parse_json(
      "{\"open\":true,\"fields\":{\"aa\":{\"type\":\"int\"}}}",
    ),
  )
  let plan = @contract.prepare_rehearsal(
    source,
    target,
    @contract.parse_json("{\"scale\":{\"aa\":2}}"),
  )
  let record = @contract.parse_json("{\"zz\":3,\"mm\":2,\"aa\":1,\"bb\":4}")
  let (report, ready) = plan.run([record])
  assert_true(ready)
  guard report is Object(batch) &&
    batch["records"] is Array(rows) &&
    rows[0] is Object(row) &&
    row["details"] is Object(preview) else {
    fail("expected ordered preview")
  }
  assert_eq(preview.keys().to_array(), ["aa", "bb", "mm", "zz"])
  assert_eq(preview["aa"], Json::number(2.0))
  assert_eq(preview["bb"], Json::number(4.0))
  assert_eq(preview["mm"], Json::number(2.0))
  assert_eq(preview["zz"], Json::number(3.0))
}

///|
test "migrated projection rejects residual unknown fields in closed targets" {
  let closed_plan = @contract.prepare_rehearsal(
    @contract.parse_contract(
      @contract.parse_json(
        "{\"fields\":{\"keep\":{\"type\":\"int\"},\"extra\":{\"type\":\"int\"}}}",
      ),
    ),
    @contract.parse_contract(
      @contract.parse_json("{\"fields\":{\"keep\":{\"type\":\"int\"}}}"),
    ),
    @contract.parse_json("{\"scale\":{\"keep\":2}}"),
  )
  let record = @contract.parse_json("{\"keep\":2,\"extra\":3}")
  let expected =
    #|{"ready":false,"passed":0,"total":1,"records":[{"index":0,"outcome":"target_rejected","details":[{"field":"extra","reason":"unknown_field"}]}]}
  let (closed_report, closed_ready) = closed_plan.run([record])
  assert_false(closed_ready)
  assert_eq(closed_report, @contract.parse_json(expected))
  let open_source_plan = @contract.prepare_rehearsal(
    @contract.parse_contract(
      @contract.parse_json(
        "{\"open\":true,\"fields\":{\"keep\":{\"type\":\"int\"}}}",
      ),
    ),
    @contract.parse_contract(
      @contract.parse_json("{\"fields\":{\"keep\":{\"type\":\"int\"}}}"),
    ),
    @contract.parse_json("{\"scale\":{\"keep\":2}}"),
  )
  let (open_report, open_ready) = open_source_plan.run([record])
  assert_false(open_ready)
  assert_eq(open_report, @contract.parse_json(expected))
}

///|
test "migrated projection keeps open-target fields absent from the source" {
  let plan = @contract.prepare_rehearsal(
    @contract.parse_contract(
      @contract.parse_json(
        "{\"open\":true,\"fields\":{\"known\":{\"type\":\"int\"}}}",
      ),
    ),
    @contract.parse_contract(
      @contract.parse_json(
        "{\"open\":true,\"fields\":{\"known\":{\"type\":\"int\"},\"added\":{\"type\":\"int\",\"max\":10},\"flag\":{\"type\":\"bool\"}}}",
      ),
    ),
    @contract.parse_json("{\"defaults\":{\"flag\":true}}"),
  )
  let record = @contract.parse_json("{\"known\":2,\"added\":99}")
  let expected =
    #|{"ready":false,"passed":0,"total":1,"records":[{"index":0,"outcome":"target_rejected","details":[{"field":"added","reason":"value_outside_domain"}]}]}
  let (report, ready) = plan.run([record])
  assert_false(ready)
  assert_eq(report, @contract.parse_json(expected))
}

///|
test "migrated projection catches required fields after a rename" {
  let plan = @contract.prepare_rehearsal(
    @contract.parse_contract(
      @contract.parse_json(
        "{\"fields\":{\"keep\":{\"type\":\"int\"},\"old\":{\"type\":\"string\"}}}",
      ),
    ),
    @contract.parse_contract(
      @contract.parse_json(
        "{\"fields\":{\"keep\":{\"type\":\"int\"},\"new\":{\"type\":\"string\"},\"old\":{\"type\":\"string\",\"required\":true}}}",
      ),
    ),
    @contract.parse_json("{\"rename\":{\"old\":\"new\"}}"),
  )
  let record = @contract.parse_json("{\"keep\":1,\"old\":\"x\"}")
  let expected =
    #|{"ready":false,"passed":0,"total":1,"records":[{"index":0,"outcome":"target_rejected","details":[{"field":"old","reason":"required"}]}]}
  for diagnostics in [true, false] {
    let (report, ready) = plan.run([record], diagnostics~)
    assert_false(ready)
    assert_eq(report, @contract.parse_json(expected))
  }
}

///|
test "migrated projection matches touched-rule validation and preview isolation" {
  let source =
    #|{"open":true,"fields":{"a":{"type":"int"},"b":{"type":"int"},"n":{"type":"int"},"d":{"type":"int"},"mode":{"type":"string"},"flag":{"type":"string"},"note":{"type":"int","nullable":true},"keep00":{"type":"int"},"keep01":{"type":"int"},"keep02":{"type":"int"},"keep03":{"type":"int"},"keep04":{"type":"int"},"keep05":{"type":"int"},"keep06":{"type":"int"},"keep07":{"type":"int"},"keep08":{"type":"int"},"keep09":{"type":"int"}}}
  let target =
    #|{"open":true,"fields":{"zone":{"type":"int"},"n":{"type":"int","max":10},"d":{"type":"int","max":10},"mode":{"type":"string","allowed":["new","other"]},"flag":{"type":"bool"},"note":{"type":"int"},"keep00":{"type":"int"},"keep01":{"type":"int"},"keep02":{"type":"int"},"keep03":{"type":"int"},"keep04":{"type":"int"},"keep05":{"type":"int"},"keep06":{"type":"int"},"keep07":{"type":"int"},"keep08":{"type":"int"},"keep09":{"type":"int"}}}
  let migration =
    #|{"rename":{"a":"zone","b":"zone"},"merge_equal_renames":true,"scale":{"n":2},"divide":{"d":2},"remap":{"mode":{"old":"new"}},"defaults":{"flag":true},"replace_null":{"note":7}}
  let plan = @contract.prepare_rehearsal(
    @contract.parse_contract(@contract.parse_json(source)),
    @contract.parse_contract(@contract.parse_json(target)),
    @contract.parse_json(migration),
  )
  let records = [
    (
      #|{"a":3,"b":3,"n":6,"d":4,"mode":"old","note":null,"extra":{"k":[1,2]}}
    ),
    (
      #|{"a":3,"b":4,"n":1,"d":4,"mode":"old","note":null}
    ),
    (
      #|{"a":3,"b":3,"n":1,"d":30,"mode":"old","note":null}
    ),
    (
      #|{"a":3,"b":3,"n":1,"d":2,"mode":"bad","note":null}
    ),
    (
      #|{"a":3,"b":3,"n":1,"d":2,"mode":"other","flag":"bad","note":null}
    ),
    (
      #|{"a":3,"b":3,"n":1,"d":2,"mode":"new","note":null,"extra":{"k":[1,2]}}
    ),
    (
      #|{"a":3,"b":3,"n":1,"d":2,"mode":"other","note":null,"keep00":5}
    ),
  ].map(raw => try! @contract.parse_json(raw))
  let expected_outcomes = [
    "target_rejected", "rename_collision", "target_rejected", "target_rejected",
    "target_rejected", "ready", "ready",
  ]
  let expected_details = [
    "{\"field\":\"n\",\"reason\":\"value_outside_domain\"}", "\"zone\"", "{\"field\":\"d\",\"reason\":\"value_outside_domain\"}",
    "{\"field\":\"mode\",\"reason\":\"value_outside_domain\"}", "{\"field\":\"flag\",\"reason\":\"value_outside_domain\"}",
  ]
  for diagnostics in [true, false] {
    let (report, ready) = plan.run(records, diagnostics~)
    assert_false(ready)
    guard report is Object(batch) && batch["records"] is Array(rows) else {
      fail("expected migrated report rows")
    }
    assert_eq(batch["passed"], Json::number(2.0))
    for i in 0..<records.length() {
      guard rows[i] is Object(row) else { fail("expected migrated row") }
      assert_eq(row["outcome"], Json::string(expected_outcomes[i]))
    }
    for i in 0..<expected_details.length() {
      guard rows[i] is Object(row) else { fail("expected rejected row") }
      let detail = if i == 1 {
        @contract.parse_json(expected_details[i])
      } else {
        Json::array([@contract.parse_json(expected_details[i])])
      }
      assert_eq(row["details"], detail)
    }
    guard rows[5] is Object(ready_row) && rows[6] is Object(default_row) else {
      fail("expected ready rows")
    }
    if diagnostics {
      assert_eq(ready_row["details"], Json::null())
      assert_eq(default_row["details"], Json::null())
    } else {
      guard ready_row["details"] is Object(preview) &&
        preview["extra"] is Object(nested) &&
        nested["k"] is Array(values) else {
        fail("expected migrated preview")
      }
      assert_eq(preview["note"], Json::number(7.0))
      assert_eq(preview["flag"], Json::boolean(true))
      assert_eq(preview["mode"], Json::string("new"))
      assert_eq(values, [Json::number(1.0), Json::number(2.0)])
      guard records[5] is Object(original) &&
        original["extra"] is Object(source_nested) &&
        source_nested["k"] is Array(source_values) else {
        fail("expected original migrated record")
      }
      values[0] = Json::number(9.0)
      assert_eq(source_values, [Json::number(1.0), Json::number(2.0)])
      guard default_row["details"] is Object(default_preview) else {
        fail("expected defaulted preview")
      }
      assert_eq(default_preview["flag"], Json::boolean(true))
      assert_eq(default_preview["keep00"], Json::number(5.0))
    }
  }
}

///|
test "migrated projection can skip every target field when rules only remove retired ones" {
  let plan = @contract.prepare_rehearsal(
    @contract.parse_contract(
      @contract.parse_json(
        "{\"open\":true,\"fields\":{\"a\":{\"type\":\"int\"},\"retired\":{\"type\":\"int\"}}}",
      ),
    ),
    @contract.parse_contract(
      @contract.parse_json(
        "{\"open\":true,\"fields\":{\"a\":{\"type\":\"int\"}}}",
      ),
    ),
    @contract.parse_json("{\"drop\":[\"retired\"]}"),
  )
  let record = @contract.parse_json(
    "{\"a\":1,\"retired\":2,\"extra\":{\"k\":[1,2]}}",
  )
  let (full_report, full_ready) = plan.run([record])
  assert_true(full_ready)
  guard full_report is Object(batch) &&
    batch["records"] is Array(rows) &&
    rows[0] is Object(row) &&
    row["details"] is Object(preview) &&
    preview["extra"] is Object(nested) &&
    nested["k"] is Array(values) else {
    fail("expected full preview with empty projection")
  }
  assert_eq(preview.keys().to_array(), ["a", "extra"])
  assert_eq(values, [Json::number(1.0), Json::number(2.0)])
  guard record is Object(original) &&
    original["extra"] is Object(source_nested) &&
    source_nested["k"] is Array(source_values) else {
    fail("expected original record")
  }
  values[0] = Json::number(9.0)
  assert_eq(source_values, [Json::number(1.0), Json::number(2.0)])
  let (diagnostic_report, diagnostic_ready) = plan.run(
    [record],
    diagnostics=true,
  )
  assert_true(diagnostic_ready)
  guard diagnostic_report is Object(diagnostic_batch) &&
    diagnostic_batch["records"] is Array(diagnostic_rows) &&
    diagnostic_rows[0] is Object(diagnostic_row) else {
    fail("expected diagnostics row")
  }
  assert_eq(diagnostic_row["details"], Json::null())
}

///|
test "migrated projection preserves closed-target violation order" {
  let plan = @contract.prepare_rehearsal(
    @contract.parse_contract(
      @contract.parse_json(
        "{\"fields\":{\"a\":{\"type\":\"int\"},\"b\":{\"type\":\"int\"},\"c\":{\"type\":\"int\"},\"d\":{\"type\":\"int\"},\"e\":{\"type\":\"int\"},\"f\":{\"type\":\"int\"}}}",
      ),
    ),
    @contract.parse_contract(
      @contract.parse_json(
        "{\"fields\":{\"a\":{\"type\":\"int\",\"max\":5},\"b\":{\"type\":\"int\",\"required\":true},\"c\":{\"type\":\"int\",\"max\":10},\"d\":{\"type\":\"int\"},\"e\":{\"type\":\"int\"},\"f\":{\"type\":\"int\"}}}",
      ),
    ),
    @contract.parse_json("{\"scale\":{\"c\":2}}"),
  )
  let record = @contract.parse_json("{\"a\":9,\"c\":100}")
  let expected =
    #|{"ready":false,"passed":0,"total":1,"records":[{"index":0,"outcome":"target_rejected","details":[{"field":"a","reason":"value_outside_domain"},{"field":"b","reason":"required"},{"field":"c","reason":"value_outside_domain"}]}]}
  let (report, ready) = plan.run([record])
  assert_false(ready)
  assert_eq(report, @contract.parse_json(expected))
}

///|
test "compact preview leaves stay independent when reused and later nested" {
  let schema = @contract.parse_contract(
    @contract.parse_json(
      "{\"open\":true,\"fields\":{\"n\":{\"type\":\"int\"}}}",
    ),
  )
  let plan = @contract.prepare_rehearsal(
    schema,
    schema,
    @contract.parse_json("{\"scale\":{\"n\":2}}"),
  )
  let leaf = @contract.parse_json("{\"id\":1,\"weight\":2.500,\"label\":null}")
  let record = Json::object(
    Map([("n", Json::number(3.0)), ("events", Json::array([leaf, leaf]))]),
  )
  let (result, ready) = plan.run([record])
  assert_true(ready)
  guard result is Object(batch) &&
    batch["records"] is Array(rows) &&
    rows[0] is Object(row) &&
    row["details"] is Object(details) &&
    details["events"] is Array(events) &&
    events[0] is Object(left) &&
    events[1] is Object(right) &&
    leaf is Object(original) else {
    fail("missing events")
  }
  assert_eq(details["n"], Json::number(6.0))
  assert_eq(left["weight"].stringify(), "2.500")
  left["id"] = Json::null()
  assert_eq(right["id"], Json::number(1.0))
  assert_eq(original["id"], Json::number(1.0))
  original["label"] = Json::array([leaf])
  try plan.run([record]) |> ignore catch {
    @contract.ContractError(message) =>
      assert_eq(message, "preview cannot copy cyclic JSON")
  } noraise {
    _ => fail("cycle introduced after a successful run")
  }
  assert_eq(right["label"], Json::null())
}

///|
test "empty rule sets still enforce target constraints in both report modes" {
  let source =
    #|{"open":true,"fields":{"a":{"type":"int"},"b":{"type":"bool"},"c":{"type":"int"}}}
  let target =
    #|{"open":true,"fields":{"a":{"type":"int","max":4},"b":{"type":"bool","required":true},"c":{"type":"int"}}}
  let rules =
    #|{"drop":[],"defaults":{},"rename":{},"remap":{},"replace_null":{},"divide":{},"scale":{}}
  let plan = @contract.prepare_rehearsal(
    @contract.parse_contract(@contract.parse_json(source)),
    @contract.parse_contract(@contract.parse_json(target)),
    @contract.parse_json(rules),
  )
  let valid = @contract.parse_json("{\"b\":false,\"a\":1,\"extra\":[1]}")
  let invalid = @contract.parse_json("{\"a\":6}")
  let errors =
    #|[{"field":"a","reason":"value_outside_domain"},{"field":"b","reason":"required"}]
  for diagnostics in [true, false] {
    let (result, ready) = plan.run([valid, invalid], diagnostics~)
    assert_false(ready)
    guard result is Object(batch) &&
      batch["records"] is Array(rows) &&
      rows[0] is Object(accepted) &&
      rows[1] is Object(rejected) else {
      fail("expected two results")
    }
    assert_eq(
      accepted["details"],
      if diagnostics {
        Json::null()
      } else {
        valid
      },
    )
    assert_eq(rejected["outcome"], Json::string("target_rejected"))
    assert_eq(rejected["details"], @contract.parse_json(errors))
  }
}

///|
test "sparse drops preserve preview order and skip discarded cyclic values" {
  let source =
    #|{"open":true,"fields":{"x10":{"type":"int"},"x11":{"type":"string","nullable":true}}}
  let target =
    #|{"open":true,"fields":{"x10":{"type":"int"},"x11":{"type":"string"},"x13":{"type":"bool","required":true}}}
  let rules =
    #|{"drop":["x99","x14","x12"],"scale":{"x10":2},"replace_null":{"x11":"ok"},"defaults":{"x13":true}}
  let plan = @contract.prepare_rehearsal(
    @contract.parse_contract(@contract.parse_json(source)),
    @contract.parse_contract(@contract.parse_json(target)),
    @contract.parse_json(rules),
  )
  let cycle : Array[Json] = []
  cycle.push(Json::array(cycle))
  for capacity in [21, 65536] {
    let fields : Map[String, Json] = Map([], capacity~)
    let expected : Array[String] = []
    for i in 10..<32 {
      let name = "x" + i.to_string()
      if i == 13 {
        continue
      }
      fields[name] = match i {
        11 => Json::null()
        12 => Json::array(cycle)
        _ => Json::number(i.to_double())
      }
      if i != 12 && i != 14 {
        expected.push(name)
      }
    }
    expected.push("x13")
    let (result, ready) = plan.run([Json::object(fields)])
    assert_true(ready)
    guard result is Object(batch) &&
      batch["records"] is Array(rows) &&
      rows[0] is Object(row) &&
      row["details"] is Object(details) else {
      fail("expected migrated record")
    }
    assert_eq(details.keys().to_array(), expected)
    assert_eq(details["x10"], Json::number(20.0))
    assert_eq(details["x11"], Json::string("ok"))
    assert_eq(details["x13"], Json::boolean(true))
    assert_true(details.capacity() <= details.length() * 4)
    assert_true(fields.contains("x12"))
    assert_eq(fields["x14"], Json::number(14.0))
    assert_eq(fields["x10"], Json::number(10.0))
  }
}

///|
test "open previews preserve order and ownership across a late inversion" {
  let schema = @contract.parse_contract(
    @contract.parse_json("{\"open\":true,\"fields\":{}}"),
  )
  let plan = @contract.prepare_rehearsal(
    schema,
    schema,
    @contract.parse_json("{}"),
  )
  let original = @contract.parse_json("{\"\":0,\"z\":1,\"aa\":2,\"🐟\":[3]}")
  let shuffled = @contract.parse_json("{\"\":0,\"z\":1,\"🐟\":[3],\"aa\":2}")
  let (result, ready) = plan.run([original, shuffled, original])
  assert_true(ready)
  guard result is Object(batch) &&
    batch["records"] is Array(rows) &&
    rows[0] is Object(one) &&
    rows[1] is Object(two) &&
    rows[2] is Object(three) &&
    one["details"] is Object(preview) &&
    preview["🐟"] is Array(nested) else {
    fail("missing preview")
  }
  let expected = original.stringify()
  assert_eq(one["details"].stringify(), expected)
  assert_eq(two["details"].stringify(), expected)
  nested.push(Json::null())
  preview.remove("aa")
  assert_eq(three["details"].stringify(), expected)
  assert_eq(original.stringify(), expected)
}

///|
test "remap validation follows field and choice order before later rules" {
  let before =
    #|{"fields":{"old":{"type":"string","allowed":["a","b"]},"keep":{"type":"string"}}}
  let after =
    #|{"fields":{"new":{"type":"string","allowed":["ok"]},"keep":{"type":"string"}}}
  let source = @contract.parse_contract(@contract.parse_json(before))
  let target = @contract.parse_contract(@contract.parse_json(after))
  let first_value =
    #|{"rename":{"old":"new"},"remap":{"old":{"a":"bad","c":"ok"},"keep":{"x":false}},"scale":{"old":-1}}
  let first_key =
    #|{"rename":{"old":"new"},"remap":{"old":{"c":"bad","a":"bad"},"keep":{"x":false}}}
  let first_field =
    #|{"rename":{"old":"new"},"remap":{"keep":{"x":false},"old":{"c":"bad"}}}
  for
    (text, expected) in [
      (first_value, "remap value must be a valid target choice: new"),
      (first_key, "remap key must be a valid source choice: old"),
      (first_field, "remap value must be a valid target choice: keep"),
    ] {
    try
      @contract.prepare_rehearsal(source, target, @contract.parse_json(text))
      |> ignore
    catch {
      @contract.ContractError(message) => assert_eq(message, expected)
    } noraise {
      _ => fail("accepted invalid remap")
    }
  }
}

///|
test "projected migrations check both rename ends, conversions and untouched constraints" {
  let source = @contract.parse_contract(
    @contract.parse_json(
      (
        #|{"fields":{"id":{"type":"int"},"a":{"type":"int"},"b":{"type":"int"},"c":{"type":"int"},"k":{"type":"int"},"s":{"type":"string","nullable":true}}}
      ),
    ),
  )
  let target = @contract.parse_contract(
    @contract.parse_json(
      (
        #|{"fields":{"id":{"type":"int"},"a":{"type":"int","required":true},"b":{"type":"int","max":5},"c":{"type":"int","max":7},"k":{"type":"int","max":4},"s":{"type":"string","required":true},"d":{"type":"bool","required":true}}}
      ),
    ),
  )
  let rules = @contract.parse_json(
    (
      #|{"rename":{"a":"b"},"drop":["b"],"scale":{"c":2},"replace_null":{"s":"ok"},"defaults":{"d":true}}
    ),
  )
  let plan = @contract.prepare_rehearsal(source, target, rules)
  let row = @contract.parse_json(
    (
      #|{"id":0,"a":7,"b":1,"c":4,"k":6,"s":null}
    ),
  )
  let expected = @contract.parse_json(
    (
      #|[{"field":"a","reason":"required"},{"field":"b","reason":"value_outside_domain"},{"field":"c","reason":"value_outside_domain"},{"field":"k","reason":"value_outside_domain"}]
    ),
  )
  for diagnostics in [true, false] {
    let (summary, passed) = plan.run([row], diagnostics~)
    assert_false(passed)
    guard summary is Object(batch) &&
      batch["records"] is Array(records) &&
      records[0] is Object(entry) else {
      fail("missing diagnostics")
    }
    assert_eq(entry["outcome"], Json::string("target_rejected"))
    assert_eq(entry["details"], expected)
  }
}

///|
test "scalar leaves detach across siblings and detect later container edits" {
  let schema = @contract.parse_contract(
    @contract.parse_json("{\"fields\":{},\"open\":true}"),
  )
  let plan = @contract.prepare_rehearsal(
    schema,
    schema,
    @contract.parse_json("{}"),
  )
  let leaf = @contract.parse_json("[1.50,true,null,\"x\"]")
  guard leaf is Array(source) else { fail("expected an array") }
  let row = Json::object(Map([("a", leaf), ("b", leaf)]))
  let (report, ready) = plan.run([row, row])
  assert_true(ready)
  guard report is Object(batch) &&
    batch["records"] is Array(rows) &&
    rows[0] is Object(first) &&
    rows[1] is Object(second) &&
    first["details"] is Object(left) &&
    second["details"] is Object(right) &&
    left["a"] is Array(copy) else {
    fail("expected previews")
  }
  copy.clear()
  assert_eq(source.length(), 4)
  assert_eq(left["b"].stringify(), "[1.50,true,null,\"x\"]")
  assert_eq(right["a"].stringify(), left["b"].stringify())
  source.push(leaf)
  try plan.run([row]) |> ignore catch {
    @contract.ContractError(message) =>
      assert_eq(message, "preview cannot copy cyclic JSON")
  } noraise {
    _ => fail("expected a cycle error")
  }
  assert_true(plan.run([row], diagnostics=true).1)
}

///|
test "unchanged migrations keep repeated previews separate from input" {
  let schema_text =
    #|{"open":true,"fields":{"a":{"type":"int"}}}
  let schema = @contract.parse_contract(@contract.parse_json(schema_text))
  let migration =
    #|{"scale":{"a":1}}
  let plan = @contract.prepare_rehearsal(
    schema,
    schema,
    @contract.parse_json(migration),
  )
  let original : Map[String, Json] = Map([], capacity=8)
  for key in ["a", "b", "c", "d", "e", "f", "g", "h"] {
    original[key] = Json::number(1.0)
  }
  let record = Json::object(original)
  let (out, ready) = plan.run([record, record])
  assert_true(ready)
  guard out is Object(batch) &&
    batch["records"] is Array(rows) &&
    rows[0] is Object(r0) &&
    rows[1] is Object(r1) &&
    r0["details"] is Object(first) &&
    r1["details"] is Object(second) else {
    fail("missing previews")
  }
  first["b"] = Json::null()
  assert_eq(original["b"], Json::number(1.0))
  assert_eq(second["b"], Json::number(1.0))
}

///|
test "small closed rewrites preserve numbers when conversion tables are empty" {
  let source =
    #|{"fields":{"a":{"type":"int","nullable":true},"b":{"type":"int","nullable":true}}}
  let schema = @contract.parse_contract(@contract.parse_json(source))
  let replace =
    #|{"replace_null":{"a":2,"b":3}}
  let scale =
    #|{"scale":{"a":1,"b":1}}
  let input =
    #|{"a":1,"b":null}
  for rules in [replace, scale] {
    let plan = @contract.prepare_rehearsal(
      schema,
      schema,
      @contract.parse_json(rules),
    )
    let (out, ready) = plan.run([@contract.parse_json(input)])
    assert_true(ready)
    guard out is Object(batch) &&
      batch["records"] is Array(rows) &&
      rows[0] is Object(row) &&
      row["details"] is Object(details) else {
      fail("missing preview")
    }
    assert_eq(details["a"], Json::number(1.0))
    assert_eq(
      details["b"],
      if rules == replace {
        Json::number(3.0)
      } else {
        Json::null()
      },
    )
  }
}

///|
test "complete transfers preserve source order and leave missing fields absent" {
  let before =
    #|{"fields":{"a":{"type":"int"},"b":{"type":"int"},"c":{"type":"int"}}}
  let after =
    #|{"fields":{"z":{"type":"int"},"b":{"type":"int"}}}
  let rules =
    #|{"rename":{"a":"z"},"drop":["c"]}
  let input =
    #|{"c":3,"b":2,"a":1}
  let plan = @contract.prepare_rehearsal(
    @contract.parse_contract(@contract.parse_json(before)),
    @contract.parse_contract(@contract.parse_json(after)),
    @contract.parse_json(rules),
  )
  let records = Array::make(8, @contract.parse_json(input))
  records.push(@contract.parse_json("{\"b\":2}"))
  let (out, ready) = plan.run(records)
  assert_true(ready)
  guard out is Object(batch) &&
    batch["records"] is Array(rows) &&
    rows[0] is Object(first) &&
    rows[8] is Object(last) else {
    fail("missing previews")
  }
  assert_eq(first["details"].stringify(), "{\"z\":1,\"b\":2}")
  assert_eq(last["details"].stringify(), "{\"b\":2}")
}

///|
fn sparse_scaled_record(first : Int32, second : Int32) -> String {
  let mut text = "{\"f00\":" +
    first.to_string() +
    ",\"f01\":" +
    second.to_string()
  for i in 2..<64 {
    let padded = if i < 10 { "0" } else { "" }
    let name = "f" + padded + i.to_string()
    text += ",\"" + name + "\":" + (i + 1).to_string()
  }
  text += "}"
  text
}

///|
test "sparse scaled projections reject invalid targets before copying" {
  let mut source_text = "{\"fields\":{"
  let mut target_text = "{\"fields\":{"
  for i in 0..<64 {
    let padded = if i < 10 { "0" } else { "" }
    let name = "f" + padded + i.to_string()
    if i > 0 {
      source_text += ","
      target_text += ","
    }
    source_text += "\"" + name + "\":{\"type\":\"int\"}"
    target_text += "\"" + name + "\":{\"type\":\"int\""
    if i < 2 {
      target_text += ",\"max\":100"
    }
    target_text += "}"
  }
  source_text += "}}"
  target_text += "}}"
  let plan = @contract.prepare_rehearsal(
    @contract.parse_contract(@contract.parse_json(source_text)),
    @contract.parse_contract(@contract.parse_json(target_text)),
    @contract.parse_json("{\"scale\":{\"f00\":2,\"f01\":2}}"),
  )
  let records = [
    @contract.parse_json(sparse_scaled_record(10, 20)),
    @contract.parse_json(sparse_scaled_record(60, 70)),
    @contract.parse_json(sparse_scaled_record(11, 21)),
  ]
  let (out, ready) = plan.run(records)
  assert_false(ready)
  guard out is Object(batch) &&
    batch["records"] is Array(rows) &&
    rows[0] is Object(first) &&
    first["details"] is Object(first_preview) &&
    rows[1] is Object(second) &&
    rows[2] is Object(third) &&
    third["details"] is Object(third_preview) &&
    records[0] is Object(original) &&
    records[1] is Object(rejected) else {
    fail("expected sparse scaled previews")
  }
  assert_eq(first_preview["f00"], Json::number(20.0))
  assert_eq(first_preview["f01"], Json::number(40.0))
  assert_eq(second["outcome"], Json::string("target_rejected"))
  assert_eq(
    second["details"].stringify(),
    "[{\"field\":\"f00\",\"reason\":\"value_outside_domain\"},{\"field\":\"f01\",\"reason\":\"value_outside_domain\"}]",
  )
  assert_eq(third_preview["f00"], Json::number(22.0))
  assert_eq(third_preview["f01"], Json::number(42.0))
  assert_eq(first_preview.keys().to_array(), original.keys().to_array())
  assert_eq(original["f00"], Json::number(10.0))
  assert_eq(original["f01"], Json::number(20.0))
  assert_eq(rejected["f00"], Json::number(60.0))
  first_preview["f00"] = Json::number(99.0)
  assert_eq(original["f00"], Json::number(10.0))
  assert_eq(third_preview["f00"], Json::number(22.0))
  let (diag_out, diag_ready) = plan.run(records, diagnostics=true)
  assert_false(diag_ready)
  guard diag_out is Object(diag_batch) &&
    diag_batch["records"] is Array(diag_rows) &&
    diag_rows[0] is Object(diag_first) &&
    diag_rows[1] is Object(diag_second) &&
    diag_rows[2] is Object(diag_third) else {
    fail("expected sparse scaled diagnostics")
  }
  assert_eq(diag_first["outcome"], Json::string("ready"))
  assert_eq(diag_first["details"], Json::null())
  assert_eq(diag_second["outcome"], Json::string("target_rejected"))
  assert_eq(
    diag_second["details"].stringify(),
    "[{\"field\":\"f00\",\"reason\":\"value_outside_domain\"},{\"field\":\"f01\",\"reason\":\"value_outside_domain\"}]",
  )
  assert_eq(diag_third["outcome"], Json::string("ready"))
  assert_eq(diag_third["details"], Json::null())
  let (only_accepted, accepted_ready) = plan.run([
    records[0],
    @contract.parse_json(sparse_scaled_record(12, 30)),
  ])
  assert_true(accepted_ready)
  guard only_accepted is Object(accepted_batch) &&
    accepted_batch["records"] is Array(accepted_rows) &&
    accepted_rows[1] is Object(accepted_row) &&
    accepted_row["details"] is Object(accepted_preview) else {
    fail("expected accepted sparse scaled previews")
  }
  assert_eq(accepted_preview["f00"], Json::number(24.0))
  assert_eq(accepted_preview["f01"], Json::number(60.0))
}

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

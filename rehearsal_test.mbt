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

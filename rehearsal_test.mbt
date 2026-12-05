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

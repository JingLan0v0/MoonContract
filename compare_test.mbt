///|
test "inclusion produces genuine counterexamples for independent breaking changes" {
  let before =
    #|{"open":true,"fields":{"mode":{"type":"string"},"count":{"type":"int","required":true,"min":1,"max":9},"flag":{"type":"bool"}}}
  let after =
    #|{"fields":{"mode":{"type":"string","allowed":["","x"]},"count":{"type":"int","required":true,"min":1,"max":8},"name":{"type":"string","required":true}}}
  let a = @contract.parse_contract(@contract.parse_json(before))
  let b = @contract.parse_contract(@contract.parse_json(after))
  let problems = @contract.compare(a, b)
  assert_eq(problems.length(), 6)
  for finding in problems {
    assert_true(@contract.validate(a, finding.witness).is_empty())
    assert_false(@contract.validate(b, finding.witness).is_empty())
  }
  assert_true(@contract.compare(a, a).is_empty())
}

///|
test "sorted enum scan retains the first missing value and accepts supersets" {
  let previous =
    #|{"fields":{"mode":{"type":"string","allowed":["z","m","a"]}}}
  let narrower =
    #|{"fields":{"mode":{"type":"string","allowed":["z","l","b","a"]}}}
  let wider =
    #|{"fields":{"mode":{"type":"string","allowed":["z","m","b","a"]}}}
  let source = @contract.parse_contract(@contract.parse_json(previous))
  let target = @contract.parse_contract(@contract.parse_json(narrower))
  let superset = @contract.parse_contract(@contract.parse_json(wider))
  let findings = @contract.compare(source, target)
  assert_eq(findings.length(), 1)
  assert_eq(findings[0].witness, @contract.parse_json("{\"mode\":\"m\"}"))
  assert_true(@contract.validate(source, findings[0].witness).is_empty())
  assert_false(@contract.validate(target, findings[0].witness).is_empty())
  assert_true(@contract.compare(source, superset).is_empty())
}

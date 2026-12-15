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

///|
test "wide enum membership keeps the last hit and the first missing witness" {
  let names : Array[String] = []
  for i in 0..<31 {
    names.push("service.account.permission." + (i + 100).to_string())
  }
  names.push("service.account.permission.zz")
  let target = @contract.parse_contract(enum_contract(names))
  let last = @contract.parse_contract(
    enum_contract(["service.account.permission.zz"]),
  )
  assert_true(@contract.compare(last, target).is_empty())
  for
    missing in [
      "service.account.permission.000", "service.account.permission.zzz",
    ] {
    let source = @contract.parse_contract(enum_contract([missing]))
    let findings = @contract.compare(source, target)
    assert_eq(findings.length(), 1)
    assert_eq(
      findings[0].witness,
      @contract.parse_json("{\"mode\":\"" + missing + "\"}"),
    )
  }
}

///|
test "editing one witness leaves the other required fields and records intact" {
  let original =
    #|{"fields":{"port":{"type":"int","required":true,"min":1,"max":9},"safe":{"type":"bool","required":true}}}
  let tightened =
    #|{"fields":{"port":{"type":"int","required":true,"min":1,"max":8},"safe":{"type":"string","required":true}}}
  let source = @contract.parse_contract(@contract.parse_json(original))
  let target = @contract.parse_contract(@contract.parse_json(tightened))
  let findings = @contract.compare(source, target)
  assert_eq(findings.length(), 2)
  for f in findings {
    assert_true(@contract.validate(source, f.witness).is_empty())
    assert_false(@contract.validate(target, f.witness).is_empty())
  }
  guard findings[0].witness is Object(fields) else {
    fail("expected a witness record")
  }
  fields["safe"] = Json::string("changed")
  assert_eq(
    findings[1].witness,
    @contract.parse_json("{\"port\":1,\"safe\":false}"),
  )
}

///|
test "field replacement still reports the retirement in a closed contract" {
  let original =
    #|{"fields":{"id":{"type":"int","min":1,"required":true},"retired":{"type":"bool"}}}
  let extended =
    #|{"fields":{"id":{"type":"int","min":1,"required":true},"retired":{"type":"bool"},"next":{"type":"bool"}}}
  let replaced =
    #|{"fields":{"id":{"type":"int","min":1,"required":true},"next":{"type":"bool","required":true}}}
  let source = @contract.parse_contract(@contract.parse_json(original))
  let added = @contract.parse_contract(@contract.parse_json(extended))
  let target = @contract.parse_contract(@contract.parse_json(replaced))
  assert_true(@contract.compare(source, added).is_empty())
  let findings = @contract.compare(source, target)
  assert_eq(findings.map(finding => finding.reason), [
    "new_required", "removed_field",
  ])
  assert_eq(findings[0].witness, @contract.parse_json("{\"id\":1}"))
  assert_eq(
    findings[1].witness,
    @contract.parse_json("{\"id\":1,\"retired\":false}"),
  )
  for finding in findings {
    assert_true(@contract.validate(source, finding.witness).is_empty())
    assert_false(@contract.validate(target, finding.witness).is_empty())
  }
}

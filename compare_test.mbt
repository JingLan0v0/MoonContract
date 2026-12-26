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

///|
test "interleaved changes keep retired witnesses last and independent" {
  let before =
    #|{"open":true,"fields":{"z":{"type":"int"},"a":{"type":"int"},"d":{"type":"bool","required":true},"f":{"type":"bool"},"h":{"type":"int"}}}
  let after =
    #|{"fields":{"b":{"type":"string","nullable":true,"required":true},"d":{"type":"bool","required":true},"g":{"type":"bool","nullable":true},"h":{"type":"int","min":0}}}
  let a = @contract.parse_contract(@contract.parse_json(before))
  let b = @contract.parse_contract(@contract.parse_json(after))
  let findings = @contract.compare(a, b)
  assert_eq(findings.map(f => (f.field, f.reason)), [
    ("b", "new_required"),
    ("b", "previously_unrestricted"),
    ("g", "previously_unrestricted"),
    ("h", "narrowed_domain"),
    ("a", "removed_field"),
    ("f", "removed_field"),
    ("z", "removed_field"),
    ("_extra", "closed_record"),
  ])
  for finding in findings {
    assert_true(@contract.validate(a, finding.witness).is_empty())
    assert_false(@contract.validate(b, finding.witness).is_empty())
  }
  assert_true(@contract.compare(b, a).is_empty())
  guard findings[1].witness is Object(row) && row["b"] is Array(items) else {
    fail("missing witness")
  }
  items.push(Json::null())
  row["d"] = Json::null()
  assert_eq(findings[2].witness, @contract.parse_json("{\"d\":false,\"g\":[]}"))
  assert_eq(
    @contract.compare(a, b)[1].witness,
    @contract.parse_json("{\"d\":false,\"b\":[]}"),
  )
}

///|
test "using one source with multiple targets keeps each witness independent" {
  let original =
    #|{"fields":{"p":{"type":"int","min":2,"max":8,"required":true},"q":{"type":"string","allowed":["a","b"],"required":true}}}
  let first =
    #|{"open":true,"fields":{"p":{"type":"int","max":7}}}
  let second =
    #|{"open":true,"fields":{"q":{"type":"string","allowed":["a"]}}}
  let source = @contract.parse_contract(@contract.parse_json(original))
  let a = @contract.parse_contract(@contract.parse_json(first))
  let b = @contract.parse_contract(@contract.parse_json(second))
  let example = @contract.compare(source, a)[0].witness
  guard example is Object(fields) else { fail("expected witness") }
  fields.remove("q")
  fields["p"] = Json::null()
  fields["extra"] = Json::boolean(true)
  assert_eq(
    @contract.compare(source, b)[0].witness,
    @contract.parse_json("{\"p\":2,\"q\":\"b\"}"),
  )
  assert_eq(
    @contract.compare(source, a)[0].witness,
    @contract.parse_json("{\"p\":8,\"q\":\"a\"}"),
  )
  assert_true(@contract.compare(source, source).is_empty())
}

///|
test "required witness template at capacity boundary keeps findings independent" {
  let mut source_fields = ""
  let mut target_fields = ""
  for i in 0..<13 {
    let name = "f" + i.to_string()
    if i > 0 {
      source_fields = source_fields + ","
      target_fields = target_fields + ","
    }
    source_fields = source_fields +
      "\"" +
      name +
      "\":{\"type\":\"int\",\"required\":true,\"min\":0,\"max\":1000}"
    target_fields = target_fields +
      "\"" +
      name +
      "\":{\"type\":\"int\",\"required\":true,\"min\":0,\"max\":100}"
  }
  let source = @contract.parse_contract(
    @contract.parse_json("{\"fields\":{" + source_fields + "}}"),
  )
  let target = @contract.parse_contract(
    @contract.parse_json("{\"fields\":{" + target_fields + "}}"),
  )
  let findings = @contract.compare(source, target)
  assert_eq(findings.length(), 13)
  for finding in findings {
    assert_true(@contract.validate(source, finding.witness).is_empty())
    assert_false(@contract.validate(target, finding.witness).is_empty())
  }
  let first_before = findings[0].witness.stringify()
  guard findings[1].witness is Object(second_fields) else {
    fail("expected object witness")
  }
  second_fields["f0"] = Json::number(999.0)
  assert_eq(findings[0].witness.stringify(), first_before)
  assert_true(@contract.validate(source, findings[0].witness).is_empty())
  assert_false(@contract.validate(target, findings[0].witness).is_empty())
}

///|
test "aligned enum prefixes keep the first missing value across insertions" {
  let source = @contract.parse_contract(
    @contract.parse_json(
      "{\"fields\":{\"mode\":{\"type\":\"string\",\"required\":true,\"allowed\":[\"a\",\"b\",\"d\"]}}}",
    ),
  )
  let same_prefix = @contract.parse_contract(
    @contract.parse_json(
      "{\"fields\":{\"mode\":{\"type\":\"string\",\"required\":true,\"allowed\":[\"a\",\"b\",\"c\",\"d\"]}}}",
    ),
  )
  let missing_between = @contract.parse_contract(
    @contract.parse_json(
      "{\"fields\":{\"mode\":{\"type\":\"string\",\"required\":true,\"allowed\":[\"a\",\"c\",\"d\"]}}}",
    ),
  )
  assert_true(@contract.compare(source, same_prefix).is_empty())
  let findings = @contract.compare(source, missing_between)
  assert_eq(findings.length(), 1)
  assert_eq(findings[0].field, "mode")
  assert_eq(findings[0].witness, @contract.parse_json("{\"mode\":\"b\"}"))
  assert_true(@contract.validate(source, findings[0].witness).is_empty())
  assert_false(
    @contract.validate(missing_between, findings[0].witness).is_empty(),
  )
  let tail = @contract.parse_contract(
    @contract.parse_json(
      "{\"fields\":{\"mode\":{\"type\":\"string\",\"required\":true,\"allowed\":[\"a\",\"b\",\"c\"]}}}",
    ),
  )
  let extra_tail = @contract.parse_contract(
    @contract.parse_json(
      "{\"fields\":{\"mode\":{\"type\":\"string\",\"required\":true,\"allowed\":[\"a\",\"b\",\"c\",\"d\"]}}}",
    ),
  )
  assert_eq(@contract.compare(tail, extra_tail).length(), 0)
  let longer = @contract.parse_contract(
    @contract.parse_json(
      "{\"fields\":{\"mode\":{\"type\":\"string\",\"required\":true,\"allowed\":[\"a\",\"b\",\"c\",\"e\"]}}}",
    ),
  )
  let extended = @contract.compare(longer, extra_tail)
  assert_eq(extended.length(), 1)
  assert_eq(extended[0].witness, @contract.parse_json("{\"mode\":\"e\"}"))
}

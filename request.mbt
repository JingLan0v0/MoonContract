///|
let violation_members : Map[String, (Violation) -> Json] = Map([
  ("field", item => Json::string(item.field)),
  ("reason", item => Json::string(item.reason)),
])

///|
fn violations_json(items : Array[Violation]) -> Json {
  Json::array(
    items.map(item => {
      Json::object(violation_members.map((_, read) => read(item)))
    }),
  )
}

///|
fn finding_json(finding : Finding) -> Json {
  Json::object(
    Map([
      ("field", Json::string(finding.field)),
      ("reason", Json::string(finding.reason)),
      ("witness", finding.witness),
    ]),
  )
}

///|
fn compatibility(findings : Array[Finding]) -> Json {
  Json::object(
    Map([
      ("compatible", Json::boolean(findings.is_empty())),
      ("findings", Json::array(findings.map(finding_json))),
    ]),
  )
}

///|
pub fn execute(value : Json) -> (Json, Bool) raise ContractError {
  let request = object(value, "request")
  guard request.get("mode") is Some(String(mode)) else {
    raise ContractError("mode must be compare, both, validate, or rehearse")
  }
  match mode {
    "compare" => {
      keys(request, ["mode", "source", "target"])
      guard request.get("source") is Some(a) && request.get("target") is Some(b) else {
        raise ContractError("compare requires source and target")
      }
      let same = physical_equal(a, b)
      let source = parse_contract(a)
      let target = if same { source } else { parse_contract(b) }
      let forward : Array[Finding] = if same {
        []
      } else {
        compare(source, target)
      }
      (compatibility(forward), forward.is_empty())
    }
    "both" => {
      keys(request, ["mode", "source", "target"])
      guard request.get("source") is Some(a) && request.get("target") is Some(b) else {
        raise ContractError("compare requires source and target")
      }
      let same = physical_equal(a, b)
      let source = parse_contract(a)
      let target = if same { source } else { parse_contract(b) }
      let forward : Array[Finding] = if same {
        []
      } else {
        compare(source, target)
      }
      let reverse : Array[Finding] = if same {
        []
      } else {
        compare(target, source)
      }
      let passed = forward.length() == 0 && reverse.length() == 0
      (
        Json::object(
          Map([
            ("compatible", Json::boolean(passed)),
            ("source_to_target", compatibility(forward)),
            ("target_to_source", compatibility(reverse)),
          ]),
        ),
        passed,
      )
    }
    "rehearse" => rehearse(request)
    "validate" => {
      keys(request, ["mode", "contract", "record"])
      guard request.get("contract") is Some(declaration) &&
        request.get("record") is Some(record) else {
        raise ContractError("validate requires contract and record")
      }
      let faults = validate(parse_contract(declaration), record)
      let passed = faults.is_empty()
      (
        Json::object(
          Map([
            ("valid", Json::boolean(passed)),
            ("violations", violations_json(faults)),
          ]),
        ),
        passed,
      )
    }
    _ =>
      raise ContractError("mode must be compare, both, validate, or rehearse")
  }
}

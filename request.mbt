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
pub fn execute(value : Json) -> (Json, Bool) raise ContractError {
  let request = object(value, "request")
  match request.get("mode") {
    Some(String("compare")) => {
      keys(request, ["mode", "source", "target"])
      guard request.get("source") is Some(a) && request.get("target") is Some(b) else {
        raise ContractError("compare requires source and target")
      }
      let findings = compare(parse_contract(a), parse_contract(b))
      let passed = findings.is_empty()
      (
        Json::object(
          Map([
            ("compatible", Json::boolean(passed)),
            ("findings", Json::array(findings.map(finding_json))),
          ]),
        ),
        passed,
      )
    }
    Some(String("validate")) => {
      keys(request, ["mode", "contract", "record"])
      guard request.get("contract") is Some(declaration) &&
        request.get("record") is Some(record) else {
        raise ContractError("validate requires contract and record")
      }
      let faults = validate(parse_contract(declaration), record)
      let passed = faults.is_empty()
      let entries = faults.map(fault => {
        Json::object(
          Map([
            ("field", Json::string(fault.field)),
            ("reason", Json::string(fault.reason)),
          ]),
        )
      })
      (
        Json::object(
          Map([
            ("valid", Json::boolean(passed)),
            ("violations", Json::array(entries)),
          ]),
        ),
        passed,
      )
    }
    _ => raise ContractError("mode must be compare or validate")
  }
}

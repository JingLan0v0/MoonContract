///|
pub(all) suberror ContractError {
  ContractError(String)
}

///|
priv struct EnumValues {
  sorted : Array[String]
  mut lookups : Int32
  mut members : Map[String, Unit]?
}

///|
fn EnumValues::from_sorted(sorted : Array[String]) -> EnumValues {
  { sorted, lookups: 0, members: None, }
}

///|
fn EnumValues::contains(self : EnumValues, value : String) -> Bool {
  if self.sorted.length() <= 4 {
    return self.sorted.contains(value)
  }
  match self.members {
    Some(members) => members.contains(value)
    None => {
      let values = self.sorted
      let mut low = 0
      let mut high = values.length()
      let mut found = false
      while low < high {
        let middle = (low + high) >> 1
        let candidate = values.unsafe_get(middle)
        let order = candidate.compare(value)
        if order == 0 {
          found = true
          break
        } else if order < 0 {
          low = middle + 1
        } else {
          high = middle
        }
      }
      self.lookups += 1
      if self.lookups >= 64 {
        let members : Map[String, Unit] = Map([], capacity=values.length())
        for item in values {
          members[item] = ()
        }
        self.members = Some(members)
      }
      found
    }
  }
}

///|
priv enum Domain {
  Integer(Int32, Int32)
  Text(EnumValues?)
  Flag
}

///|
priv struct Field {
  required : Bool
  nullable : Bool
  domain : Domain
}

///|
pub struct Contract {
  priv fields : Map[String, Field]
  priv ordered : Array[(String, Field)]
  priv required_fields : Array[(String, Field)]
  priv mut witness_template : Map[String, Json]?
  priv mut missing_fields : Array[Violation]?
  priv open : Bool
}

///|
fn object(
  value : Json,
  label : String,
) -> Map[String, Json] raise ContractError {
  guard value is Object(fields) else {
    raise ContractError(label + " must be an object")
  }
  fields
}

///|
fn keys(
  fields : Map[String, Json],
  allowed : Array[String],
) -> Unit raise ContractError {
  for key in fields.keys() {
    if !allowed.contains(key) {
      raise ContractError("unknown key " + key)
    }
  }
}

///|
fn boolean_option(value : Json?, label : String) -> Bool raise ContractError {
  match value {
    None | Some(False) => false
    Some(True) => true
    _ => raise ContractError(label + " must be boolean")
  }
}

///|
fn integer_value(
  value : Json,
  low~ : Int32 = -1000000,
  high~ : Int32 = 1000000,
) -> Int32? {
  guard value is Number(n, repr~) &&
    n >= low.to_double() &&
    n <= high.to_double() else {
    return None
  }
  let i = n.to_int()
  if n != i.to_double() {
    return None
  }
  if repr is Some(s) && s != i.to_string() && !(i == 0 && s == "-0") {
    return None
  }
  Some(i)
}

///|
fn integer_bound(value : Json?, fallback : Int32) -> Int32 raise ContractError {
  match value {
    None => fallback
    Some(n) => {
      guard integer_value(n) is Some(i) else {
        raise ContractError("expected an integer in -1000000..1000000")
      }
      i
    }
  }
}

///|
fn enum_values(value : Json?) -> EnumValues? raise ContractError {
  guard value is Some(raw) else { return None }
  guard raw is Array(values) && values.length() >= 1 && values.length() <= 32 else {
    raise ContractError("allowed must contain 1..32 strings")
  }
  let invalid = "allowed strings must be unique and at most 128 UTF-16 units"
  let sorted = values.map(value => {
    guard value is String(s) && s.length() <= 128 else {
      raise ContractError(invalid)
    }
    s
  })
  let mut ordered = true
  let mut duplicate = false
  for i in 1..<sorted.length() {
    let previous = sorted[i - 1]
    let current = sorted[i]
    if previous > current {
      ordered = false
      break
    }
    if previous == current {
      duplicate = true
    }
  }
  if ordered {
    if duplicate {
      raise ContractError(invalid)
    }
  } else {
    if sorted.length() >= 8 && sorted[0] > sorted[1] {
      let mut index = 2
      while index < sorted.length() && sorted[index - 1] > sorted[index] {
        index += 1
      }
      if index == sorted.length() {
        return Some(EnumValues::from_sorted(sorted.rev()))
      }
    }
    sorted.sort()
    for i in 1..<sorted.length() {
      if sorted.unsafe_get(i - 1) == sorted.unsafe_get(i) {
        raise ContractError(invalid)
      }
    }
  }
  Some(EnumValues::from_sorted(sorted))
}

///|
fn decode_field(value : Json) -> Field raise ContractError {
  let obj = object(value, "field")
  if obj.length() == 1 {
    let mut domain : Domain = Flag
    obj.each((key, value) => {
      domain = match (key, value) {
        ("type", String("bool")) => Flag
        ("type", String("int")) => Integer(-1000000, 1000000)
        ("type", String("string")) => Text(None)
        _ => raise ContractError("unknown field type")
      }
    })
    return { required: false, nullable: false, domain, }
  }
  let kind = match obj.get("type") {
    Some(String(kind)) if kind == "int" || kind == "string" || kind == "bool" =>
      kind
    _ => raise ContractError("unknown field type")
  }
  let mut minimum : Json? = None
  let mut maximum : Json? = None
  let mut allowed : Json? = None
  let mut required : Json? = None
  let mut nullable : Json? = None
  obj.each((key, raw) => {
    match key {
      "type" => ()
      "required" => required = Some(raw)
      "nullable" => nullable = Some(raw)
      "min" if kind == "int" => minimum = Some(raw)
      "max" if kind == "int" => maximum = Some(raw)
      "allowed" if kind == "string" => allowed = Some(raw)
      _ => raise ContractError("unknown key " + key)
    }
  })
  let domain = match kind {
    "int" => {
      let low = integer_bound(minimum, -1000000)
      let high = integer_bound(maximum, 1000000)
      if low > high {
        raise ContractError("minimum exceeds maximum")
      }
      Integer(low, high)
    }
    "string" => Text(enum_values(allowed))
    _ => Flag
  }
  {
    required: match required {
      None | Some(False) => false
      Some(True) => true
      _ => raise ContractError("required must be boolean")
    },
    nullable: boolean_option(nullable, "nullable"),
    domain,
  }
}

///|
pub fn parse_json(source : String) -> Json raise ContractError {
  if source.length() > 1048576 {
    raise ContractError("JSON input exceeds 1 Mi UTF-16 units")
  }
  @json.parse(
    source,
    max_nesting_depth=24,
    reject_duplicate_keys=true,
    preserve_number_repr=true,
  ) catch {
    _ => raise ContractError("invalid JSON text")
  }
}

///|
pub fn parse_contract(value : Json) -> Contract raise ContractError {
  let obj = object(value, "contract")
  for key in obj.keys() {
    if key != "fields" && key != "open" {
      raise ContractError("unknown key " + key)
    }
  }
  guard obj.get("fields") is Some(Object(declarations)) &&
    declarations.length() <= 64 else {
    raise ContractError("fields must be an object containing at most 64 fields")
  }
  let fields : Map[String, Field] = Map([], capacity=declarations.length())
  let declarations_by_name : Array[(String, Json)] = Array(
    capacity=declarations.length(),
  )
  let mut ordered_names = true
  declarations.each((name, declaration) => {
    let length = name.length()
    if length == 0 || length > 64 {
      raise ContractError("field names must contain 1..64 UTF-16 units")
    }
    if ordered_names &&
      declarations_by_name.last() is Some((previous, _)) &&
      previous > name {
      ordered_names = false
    }
    declarations_by_name.push((name, declaration))
  })
  if !ordered_names {
    let count = declarations_by_name.length()
    let mut descending = count >= 8 &&
      declarations_by_name[count - 2].0 > declarations_by_name[count - 1].0
    let mut i = 1
    while descending && i < count - 1 {
      descending = declarations_by_name[i - 1].0 > declarations_by_name[i].0
      i += 1
    }
    if descending {
      for left in 0..<(count / 2) {
        let right = count - left - 1
        let saved = declarations_by_name[left]
        declarations_by_name[left] = declarations_by_name[right]
        declarations_by_name[right] = saved
      }
    } else {
      declarations_by_name.sort_by_key(entry => entry.0)
    }
  }
  let ordered : Array[(String, Field)] = Array(
    capacity=declarations_by_name.length(),
  )
  let required_fields : Array[(String, Field)] = []
  for (name, declaration) in declarations_by_name {
    let field = decode_field(declaration) catch {
      ContractError(message) => raise ContractError(name + ": " + message)
    }
    fields[name] = field
    let entry = (name, field)
    ordered.push(entry)
    if field.required {
      required_fields.push(entry)
    }
  }
  {
    fields,
    ordered,
    required_fields,
    witness_template: None,
    missing_fields: None,
    open: match obj.get("open") {
      None | Some(False) => false
      Some(True) => true
      _ => raise ContractError("open must be boolean")
    },
  }
}

///|
fn accepts(domain : Domain, value : Json) -> Bool {
  match domain {
    Integer(low, high) =>
      if value is Number(n, repr~) &&
        n >= low.to_double() &&
        n <= high.to_double() {
        let i = n.to_int()
        if n == i.to_double() {
          match repr {
            Some(s) => s == i.to_string() || (i == 0 && s == "-0")
            None => true
          }
        } else {
          false
        }
      } else {
        false
      }
    Text(None) => value is String(_)
    Text(Some(allowed)) =>
      if value is String(s) {
        if allowed.sorted.length() == 1 {
          s == allowed.sorted[0]
        } else {
          allowed.contains(s)
        }
      } else {
        false
      }
    Flag => value is (True | False)
  }
}

///|
fn accepts_value(field : Field, value : Json) -> Bool {
  match field.domain {
    Integer(low, high) =>
      if value is Number(n, repr~) &&
        n >= low.to_double() &&
        n <= high.to_double() {
        let i = n.to_int()
        if n == i.to_double() {
          match repr {
            Some(s) => s == i.to_string() || (i == 0 && s == "-0")
            None => true
          }
        } else {
          false
        }
      } else if value is Null {
        field.nullable
      } else {
        false
      }
    Text(None) => value is String(_) || (value is Null && field.nullable)
    Text(Some(allowed)) =>
      if value is String(s) {
        if allowed.sorted.length() == 1 {
          s == allowed.sorted[0]
        } else {
          allowed.contains(s)
        }
      } else if value is Null {
        field.nullable
      } else {
        false
      }
    Flag => value is (True | False) || (value is Null && field.nullable)
  }
}

///|
fn accepts_text(domain : Domain, value : String) -> Bool {
  match domain {
    Text(None) => true
    Text(Some(allowed)) =>
      if allowed.sorted.length() == 1 {
        value == allowed.sorted[0]
      } else {
        allowed.contains(value)
      }
    _ => false
  }
}

///|
pub(all) struct Violation {
  field : String
  reason : String
}

///|
fn validate_record_fields(
  contract : Contract,
  values : Map[String, Json],
) -> Array[Violation] {
  let violations : Array[Violation] = []
  for (name, _) in contract.required_fields {
    if !values.contains(name) {
      violations.push({ field: name, reason: "required", })
    }
  }
  if contract.open {
    let fields = contract.fields
    let ordered = contract.ordered
    let mut position = 0
    values.each((name, value) => {
      if position < ordered.length() && ordered.unsafe_get(position).0 == name {
        let field = ordered.unsafe_get(position).1
        position += 1
        if !accepts_value(field, value) {
          violations.push({ field: name, reason: "value_outside_domain", })
        }
      } else {
        position = ordered.length()
        if fields.get(name) is Some(field) && !accepts_value(field, value) {
          violations.push({ field: name, reason: "value_outside_domain", })
        }
      }
    })
    if violations.length() > 1 {
      violations.sort_by_key(violation => violation.field)
    }
    return violations
  }
  let extra : Array[String] = []
  values.each((name, value) => {
    match contract.fields.get(name) {
      Some(field) if !accepts_value(field, value) =>
        violations.push({ field: name, reason: "value_outside_domain", })
      None => extra.push(name)
      _ => ()
    }
  })
  violations.sort_by_key(violation => violation.field)
  extra.sort()
  for name in extra {
    violations.push({ field: name, reason: "unknown_field", })
  }
  violations
}

///|
fn add_violation(
  list : Array[Violation]?,
  item : Violation,
) -> Array[Violation] {
  match list {
    Some(found) => {
      found.push(item)
      found
    }
    None => [item]
  }
}

///|
fn add_violation_key(list : Array[String]?, key : String) -> Array[String] {
  match list {
    Some(keys) => {
      keys.push(key)
      keys
    }
    None => [key]
  }
}

///|
priv struct OrderedScan {
  mut violations : Array[Violation]?
  mut extras : Array[String]?
  mut index : Int32
}

///|
fn validate_ordered_record_fast(
  contract : Contract,
  values : Map[String, Json],
) -> (Array[Violation], Bool) {
  let state : OrderedScan = { violations: None, extras: None, index: 0, }
  let ordered = contract.ordered
  values.each((key, value) => {
    let at = state.index
    if at >= 0 {
      let entry = ordered.unsafe_get(at)
      let (name, field) = entry
      if key == name {
        if accepts_value(field, value) {
          state.index = at + 1
        } else {
          state.violations = Some(
            add_violation(state.violations, {
              field: name,
              reason: "value_outside_domain",
            }),
          )
          state.index = at + 1
        }
      } else {
        state.index = -1
        match contract.fields.get(key) {
          Some(field) =>
            if !accepts_value(field, value) {
              state.violations = Some(
                add_violation(state.violations, {
                  field: key,
                  reason: "value_outside_domain",
                }),
              )
            }
          None =>
            if !contract.open {
              state.extras = Some(add_violation_key(state.extras, key))
            }
        }
      }
    } else {
      match contract.fields.get(key) {
        Some(field) =>
          if !accepts_value(field, value) {
            state.violations = Some(
              add_violation(state.violations, {
                field: key,
                reason: "value_outside_domain",
              }),
            )
          }
        None =>
          if !contract.open {
            state.extras = Some(add_violation_key(state.extras, key))
          }
      }
    }
  })
  if state.index >= 0 {
    let found = match state.violations {
      Some(found) => found
      None => []
    }
    return (found, true)
  }
  if state.extras is Some(_) && !contract.required_fields.is_empty() {
    return (validate_record_fields(contract, values), false)
  }
  let found = match state.violations {
    Some(found) => {
      found.sort_by_key(violation => violation.field)
      found
    }
    None => []
  }
  let result : Array[Violation] = match state.extras {
    Some(names) => {
      names.sort()
      for name in names {
        found.push({ field: name, reason: "unknown_field", })
      }
      found
    }
    None => found
  }
  (result, false)
}

///|
priv struct UnorderedScan {
  mut violations : Array[Violation]?
  mut extras : Array[String]?
}

///|
fn validate_unordered_record_fast(
  contract : Contract,
  values : Map[String, Json],
) -> Array[Violation] {
  let state : UnorderedScan = { violations: None, extras: None, }
  let fields = contract.fields
  values.each((key, value) => {
    match fields.get(key) {
      Some(field) =>
        if !accepts_value(field, value) {
          state.violations = Some(
            add_violation(state.violations, {
              field: key,
              reason: "value_outside_domain",
            }),
          )
        }
      None => state.extras = Some(add_violation_key(state.extras, key))
    }
  })
  if state.extras is Some(_) {
    return validate_record_fields(contract, values)
  }
  match state.violations {
    Some(found) => {
      found.sort_by_key(violation => violation.field)
      found
    }
    None => []
  }
}

///|
fn validate_ordered_record(
  contract : Contract,
  values : Map[String, Json],
) -> Array[Violation] {
  let violations : Array[Violation] = []
  let mut known = 0
  let entries = values.iter()
  let mut current = entries.next()
  for (name, field) in contract.ordered {
    let value = match current {
      Some((key, value)) if key == name => {
        current = entries.next()
        Some(value)
      }
      _ => values.get(name)
    }
    match value {
      None if field.required =>
        violations.push({ field: name, reason: "required", })
      Some(value) => {
        known += 1
        if !accepts_value(field, value) {
          violations.push({ field: name, reason: "value_outside_domain", })
        }
      }
      None => ()
    }
  }
  if !contract.open && known < values.length() {
    let extra : Array[String] = []
    for name in values.keys() {
      if !contract.fields.contains(name) {
        extra.push(name)
      }
    }
    extra.sort()
    for name in extra {
      violations.push({ field: name, reason: "unknown_field", })
    }
  }
  violations
}

///|
fn validate_sparse_required(
  contract : Contract,
  values : Map[String, Json],
) -> Array[Violation] {
  let ordered = contract.ordered
  if contract.required_fields.length() == ordered.length() &&
    values.length() <= 2 {
    let missing = match contract.missing_fields {
      Some(template) => template
      None => {
        let template : Array[Violation] = ordered.map(entry => {
          field: entry.0,
          reason: "required",
        })
        contract.missing_fields = Some(template)
        template
      }
    }
    let result = missing.copy()
    let mut removed = ordered.length()
    let mut unknown : String? = None
    values.each((key, value) => {
      let mut low = 0
      let mut high = ordered.length()
      while low < high {
        let middle = (low + high) >> 1
        if ordered.unsafe_get(middle).0.compare(key) < 0 {
          low = middle + 1
        } else {
          high = middle
        }
      }
      if low < ordered.length() && ordered.unsafe_get(low).0 == key {
        let index = low
        let slot = if index > removed { index - 1 } else { index }
        if accepts_value(ordered.unsafe_get(index).1, value) {
          result.remove(slot) |> ignore
          removed = index
        } else {
          result[slot] = { field: key, reason: "value_outside_domain", }
        }
      } else if !contract.open {
        match unknown {
          None => unknown = Some(key)
          Some(other) => {
            let (first, last) = if other < key {
              (other, key)
            } else {
              (key, other)
            }
            result.push({ field: first, reason: "unknown_field", })
            unknown = Some(last)
          }
        }
      }
    })
    if unknown is Some(key) {
      result.push({ field: key, reason: "unknown_field", })
    }
    return result
  }
  let supplied : Array[Json?] = Array::make(ordered.length(), None)
  let extra : Array[String] = []
  values.each((key, value) => {
    match ordered.binary_search_by(entry => entry.0.compare(key)) {
      Ok(index) => supplied[index] = Some(value)
      Err(_) if !contract.open => extra.push(key)
      Err(_) => ()
    }
  })
  let violations : Array[Violation] = Array(
    capacity=contract.required_fields.length(),
  )
  for index, (name, field) in ordered {
    match supplied[index] {
      None if field.required =>
        violations.push({ field: name, reason: "required", })
      Some(value) if !accepts_value(field, value) =>
        violations.push({ field: name, reason: "value_outside_domain", })
      _ => ()
    }
  }
  extra.sort()
  for name in extra {
    violations.push({ field: name, reason: "unknown_field", })
  }
  violations
}

///|
pub fn validate(contract : Contract, record : Json) -> Array[Violation] {
  validate_detailed(contract, record).0
}

///|
fn validate_detailed(
  contract : Contract,
  record : Json,
) -> (Array[Violation], Bool) {
  guard record is Object(values) else {
    return ([{ field: "", reason: "record_must_be_object", }], false)
  }
  let ordered = contract.ordered
  let declared = ordered.length()
  if declared == 0 {
    if contract.open || values.is_empty() {
      return ([], false)
    }
    let names = values.keys().to_array()
    names.sort()
    return (names.map(name => { field: name, reason: "unknown_field", }), false)
  }
  let required = contract.required_fields.length()
  let count = values.length()
  if count == 0 {
    if required == 0 {
      return ([], false)
    }
    if contract.missing_fields is Some(missing) {
      return (missing.copy(), false)
    }
    let missing : Array[Violation] = contract.required_fields.map(entry => {
      field: entry.0,
      reason: "required",
    })
    if required >= 8 {
      contract.missing_fields = Some(missing.copy())
    }
    return (missing, false)
  }
  if required >= 24 && count <= required / 24 {
    return (validate_sparse_required(contract, values), false)
  }
  if count <= declared / 2 - required ||
    (!contract.open && count > declared && required <= declared / 2) {
    return (validate_record_fields(contract, values), false)
  }
  if (count >= 16 || ordered.unsafe_get(0).0.length() >= 8) &&
    count >= 4 &&
    count <= declared {
    let keys = values.keys()
    let first_ok = match keys.next() {
      Some(first) => first == ordered.unsafe_get(0).0
      None => false
    }
    if first_ok {
      if count == declared &&
        (required == 0 || (!contract.open && required == count)) {
        return validate_ordered_record_fast(contract, values)
      }
      return (validate_ordered_record(contract, values), false)
    }
    if !contract.open && count == declared {
      return (validate_unordered_record_fast(contract, values), false)
    }
  }
  let violations : Array[Violation] = []
  let mut known = 0
  for (name, field) in ordered {
    match values.get(name) {
      None if field.required =>
        violations.push({ field: name, reason: "required", })
      Some(value) => {
        known += 1
        if !accepts_value(field, value) {
          violations.push({ field: name, reason: "value_outside_domain", })
        }
      }
      None => ()
    }
  }
  if !contract.open && known < values.length() {
    let extra : Array[String] = []
    for name in values.keys() {
      if !contract.fields.contains(name) {
        extra.push(name)
      }
    }
    extra.sort()
    for name in extra {
      violations.push({ field: name, reason: "unknown_field", })
    }
  }
  (violations, false)
}

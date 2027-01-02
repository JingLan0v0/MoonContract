///|
fn optional_object(
  value : Json?,
  name : String,
) -> Map[String, Json] raise ContractError {
  match value {
    None => Map([])
    Some(raw) => object(raw, name)
  }
}

///|
priv enum NumberConversion {
  Multiply(Int32)
  Divide(Int32)
}

///|
priv struct Migration {
  renames : Map[String, String]
  merge_equal_renames : Bool
  defaults : Map[String, Json]
  null_replacements : Map[String, Json]
  drops : Map[String, Bool]
  remaps : Map[String, Map[String, Json]]
  numbers : Map[String, NumberConversion]
}

///|
fn read_remaps(
  raw : Json?,
  source : Contract,
  target : Contract,
  moves : Map[String, String],
  drops : Map[String, Bool],
) -> Map[String, Map[String, Json]] raise ContractError {
  let remaps = optional_object(raw, "remap")
  let remap_count = remaps.length()
  if remap_count > 64 {
    raise ContractError("remap accepts at most 64 fields")
  }
  let validated : Map[String, Map[String, Json]] = if remap_count >= 8 {
    Map([], capacity=remap_count)
  } else {
    Map([])
  }
  let has_drops = !drops.is_empty()
  let has_moves = !moves.is_empty()
  remaps.each((name, raw_choices) => {
    if has_drops && drops.contains(name) {
      raise ContractError("cannot drop and remap the same field: " + name)
    }
    let dest = if has_moves { moves.get(name).unwrap_or(name) } else { name }
    guard source.fields.get(name) is Some(old_field) &&
      target.fields.get(dest) is Some(new_field) else {
      raise ContractError(
        "remap must name a retained or renamed source field: " + name,
      )
    }
    guard raw_choices is Object(choices) &&
      choices.length() > 0 &&
      choices.length() <= 32 else {
      raise ContractError("remap field must contain 1..32 choices: " + name)
    }
    let choice_count = choices.length()
    let reuse_choices = choice_count >= 8 &&
      choices.capacity() <= choice_count * 4
    let copy : Map[String, Json] = if reuse_choices {
      choices.copy()
    } else if choice_count >= 8 {
      Map([], capacity=choice_count)
    } else {
      Map([])
    }
    let remap_to_null = new_field.nullable && new_field.domain is Text(_)
    choices.each((label, replacement) => {
      if label.length() > 128 || !accepts_text(old_field.domain, label) {
        raise ContractError("remap key must be a valid source choice: " + name)
      }
      let valid_choice = match replacement {
        Null => remap_to_null
        String(value) =>
          value.length() <= 128 && accepts_text(new_field.domain, value)
        _ => false
      }
      guard valid_choice else {
        raise ContractError(
          "remap value must be a valid target choice: " + dest,
        )
      }
      if !reuse_choices {
        copy[label] = replacement
      }
    })
    validated[name] = copy
  })
  validated
}

///|
fn read_factors(
  raw : Json?,
  operation : String,
  source : Contract,
  target : Contract,
  moves : Map[String, String],
  drops : Map[String, Bool],
) -> Map[String, Int32] raise ContractError {
  let spec = optional_object(raw, operation)
  let factor_count = spec.length()
  if factor_count > 64 {
    raise ContractError(operation + " accepts at most 64 fields")
  }
  let factors : Map[String, Int32] = Map([], capacity=factor_count)
  let has_drops = !drops.is_empty()
  let has_moves = !moves.is_empty()
  for name, value in spec {
    if has_drops && drops.contains(name) {
      raise ContractError(
        "cannot drop and " + operation + " the same field: " + name,
      )
    }
    let dest = if has_moves { moves.get(name).unwrap_or(name) } else { name }
    guard source.fields.get(name) is Some(old_field) &&
      old_field.domain is Integer(_, _) &&
      target.fields.get(dest) is Some(new_field) &&
      new_field.domain is Integer(_, _) else {
      raise ContractError(operation + " must link integer fields: " + name)
    }
    guard integer_value(value) is Some(factor) && factor > 0 else {
      raise ContractError(
        operation + " factor must be an integer in 1..1000000: " + name,
      )
    }
    factors[name] = factor
  }
  factors
}

///|
fn read_migration(
  raw : Json,
  source : Contract,
  target : Contract,
) -> Migration raise ContractError {
  let spec = object(raw, "migration")
  for key in spec.keys() {
    match key {
      "rename" | "defaults" | "drop" | "remap" => ()
      "scale" | "divide" | "replace_null" | "merge_equal_renames" => ()
      _ => raise ContractError("unknown key " + key)
    }
  }
  let merge_equal_renames = boolean_option(
    spec.get("merge_equal_renames"),
    "merge_equal_renames",
  )
  let renames = optional_object(spec.get("rename"), "rename")
  let defaults = optional_object(spec.get("defaults"), "defaults")
  let rename_count = renames.length()
  if rename_count > 64 || defaults.length() > 64 {
    raise ContractError("migration accepts at most 64 renames and 64 defaults")
  }
  let moves : Map[String, String] = Map([], capacity=rename_count)
  let destinations : Map[String, Bool] = Map([], capacity=rename_count)
  let source_fields = source.fields
  let target_fields = target.fields
  for name, raw_dest in renames {
    guard raw_dest is String(dest) &&
      name != dest &&
      (source.open || source_fields.contains(name)) &&
      target_fields.contains(dest) else {
      raise ContractError(
        "rename must link distinct fields allowed by the source and declared by the target: " +
        name,
      )
    }
    let known_destinations = destinations.length()
    destinations[dest] = true
    if destinations.length() == known_destinations && !merge_equal_renames {
      raise ContractError("duplicate rename destination: " + dest)
    }
    moves[name] = dest
  }
  let default_target_fields = target.fields
  for name, default_value in defaults {
    guard default_target_fields.get(name) is Some(field) &&
      accepts_value(field, default_value) else {
      raise ContractError(
        "default must match its declared target field: " + name,
      )
    }
  }
  let null_replacements = optional_object(
    spec.get("replace_null"),
    "replace_null",
  )
  if null_replacements.length() > 64 {
    raise ContractError("replace_null accepts at most 64 fields")
  }
  for name, replacement in null_replacements {
    guard target.fields.get(name) is Some(field) &&
      accepts(field.domain, replacement) else {
      raise ContractError(
        "replace_null must give a non-null value matching its target field: " +
        name,
      )
    }
  }
  let raw_drop = spec.get("drop")
  let drop_capacity = match raw_drop {
    Some(Array(names)) => names.length().min(64)
    _ => 0
  }
  let drops : Map[String, Bool] = Map([], capacity=drop_capacity)
  if raw_drop is Some(drop) {
    guard drop is Array(names) && names.length() <= 64 else {
      raise ContractError("drop must be an array of at most 64 field names")
    }
    let source_fields = source.fields
    let target_fields = target.fields
    for raw_name in names {
      guard raw_name is String(name) &&
        (source.open || source_fields.contains(name)) &&
        (!target_fields.contains(name) || destinations.contains(name)) else {
        raise ContractError("drop must name a retired source field")
      }
      if !moves.is_empty() && moves.contains(name) {
        raise ContractError("cannot drop and rename the same field: " + name)
      }
      let known_drops = drops.length()
      drops[name] = true
      if drops.length() == known_drops {
        raise ContractError("duplicate drop field: " + name)
      }
    }
  }
  let remaps = read_remaps(spec.get("remap"), source, target, moves, drops)
  let scales = read_factors(
    spec.get("scale"),
    "scale",
    source,
    target,
    moves,
    drops,
  )
  let divisors = read_factors(
    spec.get("divide"),
    "divide",
    source,
    target,
    moves,
    drops,
  )
  let numbers : Map[String, NumberConversion] = Map(
    [],
    capacity=scales.length() + divisors.length(),
  )
  for name, factor in scales {
    numbers[name] = Multiply(factor)
  }
  for name, divisor in divisors {
    let known_numbers = numbers.length()
    numbers[name] = Divide(divisor)
    if numbers.length() == known_numbers {
      raise ContractError("cannot scale and divide the same field: " + name)
    }
  }
  {
    renames: moves,
    merge_equal_renames,
    defaults: defaults.copy(),
    null_replacements: null_replacements.copy(),
    drops,
    remaps,
    numbers,
  }
}

///|
fn check_entry(code : String, position : Int32, details : Json) -> Json {
  let entry : Map[String, Json] = Map([], capacity=3)
  entry["index"] = Json::number(position.to_double())
  entry["outcome"] = Json::string(code)
  entry["details"] = details
  Json::object(entry)
}

///|
pub struct Rehearsal {
  priv source : Contract
  priv target : Contract
  priv rules : Migration
  priv default_names : Array[String]
  priv affected_names : Array[String]
  priv rewrite_fields : Map[String, Bool]
  priv null_replacement_names : Array[String]
  priv diagnostic_names : Array[String]
  priv complete_source_names : Array[String]?
  priv ordered_source_names : Array[String]
  priv unchanged_target : Contract?
  priv migrated_target : Contract?
}

///|
fn unchanged_target_contract(source : Contract, target : Contract) -> Contract? {
  if target.ordered.length() <= 2 {
    return None
  }
  if !target.open {
    if source.open {
      return None
    }
    if source.ordered.length() > 0 &&
      !target.fields.contains(source.ordered.unsafe_get(0).0) {
      return None
    }
  }
  let ordered : Array[(String, Field)] = []
  let mut matched_source_fields = 0
  for entry in target.ordered {
    let (name, next) = entry
    let changed = match source.fields.get(name) {
      Some(previous) => {
        matched_source_fields += 1
        (next.required && !previous.required) ||
        difference(previous, next) is Some(_)
      }
      None => source.open || next.required
    }
    if changed {
      ordered.push(entry)
    }
  }
  if !target.open && matched_source_fields < source.ordered.length() {
    return None
  }
  if ordered.length() == target.ordered.length() {
    return None
  }
  Some({
    fields: Map(ordered),
    ordered,
    required_fields: ordered.filter(entry => entry.1.required),
    witness_template: None,
    missing_fields: None,
    open: true,
  })
}

///|
fn migrated_target_contract(
  source : Contract,
  target : Contract,
  rules : Migration,
  rewrite_fields : Map[String, Bool],
) -> Contract? {
  let has_defaults = !rules.defaults.is_empty()
  if !target.open {
    if source.open {
      return None
    }
    for (name, _) in source.ordered {
      if rules.drops.contains(name) || rules.renames.contains(name) {
        continue
      }
      if !target.fields.contains(name) {
        return None
      }
    }
  }
  let ordered : Array[(String, Field)] = []
  for entry in target.ordered {
    let (name, next) = entry
    let keep = rewrite_fields.contains(name) ||
      (has_defaults && rules.defaults.contains(name)) ||
      (match source.fields.get(name) {
        Some(previous) =>
          (next.required && !previous.required) ||
          difference(previous, next) is Some(_)
        None => source.open || next.required
      })
    if keep {
      ordered.push(entry)
    }
  }
  if ordered.length() >= target.ordered.length() {
    return None
  }
  Some({
    fields: Map(ordered),
    ordered,
    required_fields: ordered.filter(entry => entry.1.required),
    witness_template: None,
    missing_fields: None,
    open: true,
  })
}

///|
/// Validate and retain the rules for repeated batches.
pub fn prepare_rehearsal(
  source : Contract,
  target : Contract,
  migration : Json,
) -> Rehearsal raise ContractError {
  let rules = read_migration(migration, source, target)
  let default_names : Array[String] = rules.defaults.keys().to_array()
  default_names.sort()
  let rewrite_fields : Map[String, Bool] = Map(
    [],
    capacity=rules.renames.length() * 2 +
      rules.drops.length() +
      rules.remaps.length() +
      rules.numbers.length(),
  )
  for
    keys in [
      rules.renames.keys(),
      rules.drops.keys(),
      rules.remaps.keys(),
      rules.numbers.keys(),
    ] {
    for name in keys {
      rewrite_fields[name] = true
    }
  }
  let affected_names = rewrite_fields.keys().to_array()
  affected_names.sort()
  let null_replacement_names = rules.null_replacements.keys().to_array()
  if !rules.renames.is_empty() {
    for name in rules.renames.values() {
      if !rewrite_fields.contains(name) {
        rewrite_fields[name] = false
      }
    }
  }
  for name in null_replacement_names {
    if !rewrite_fields.contains(name) {
      rewrite_fields[name] = false
    }
  }
  let ordered_source_names = source.ordered.map(entry => entry.0)
  let complete_source_names = if source.open {
    None
  } else {
    Some(ordered_source_names)
  }
  let can_migrate = !affected_names.is_empty() ||
    !default_names.is_empty() ||
    !null_replacement_names.is_empty()
  let diagnostic_names = if !target.open || !can_migrate {
    []
  } else if complete_source_names is Some(names) {
    let selected : Array[String] = Array(capacity=names.length())
    for name in names {
      if target.fields.contains(name) || rules.renames.contains(name) {
        selected.push(name)
      }
    }
    selected
  } else {
    let names : Map[String, Bool] = Map([])
    for name in target.fields.keys() {
      names[name] = true
    }
    for name in rules.renames.keys() {
      names[name] = true
    }
    let ordered = names.keys().to_array()
    if ordered.length() > 1 {
      ordered.sort()
    }
    ordered
  }
  {
    source,
    target,
    rules,
    default_names,
    diagnostic_names,
    complete_source_names,
    ordered_source_names,
    unchanged_target: unchanged_target_contract(source, target),
    migrated_target: if can_migrate {
      migrated_target_contract(source, target, rules, rewrite_fields)
    } else {
      None
    },
    affected_names,
    rewrite_fields,
    null_replacement_names,
  }
}

///|
fn valid_batch_size(records : Array[Json]) -> Bool {
  records.length() > 0 && records.length() <= 256
}

///|
/// Apply the prepared rules and return the report and readiness verdict.
pub fn Rehearsal::run(
  self : Rehearsal,
  records : Array[Json],
  diagnostics~ : Bool = false,
) -> (Json, Bool) raise ContractError {
  if !valid_batch_size(records) {
    raise ContractError("rehearsal requires 1..256 records")
  }
  apply_batch(self, records, !diagnostics)
}

///|
fn rehearse(request : Map[String, Json]) -> (Json, Bool) raise ContractError {
  keys(request, ["mode", "source", "target", "migration", "records", "report"])
  let include_values = match request.get("report") {
    None | Some(String("full")) => true
    Some(String("diagnostics")) => false
    _ => raise ContractError("report must be full or diagnostics")
  }
  guard request.get("source") is Some(old_schema) &&
    request.get("target") is Some(new_schema) &&
    request.get("migration") is Some(migration) &&
    request.get("records") is Some(Array(records)) &&
    valid_batch_size(records) else {
    raise ContractError(
      "rehearse requires source, target, migration and 1..256 records",
    )
  }
  let plan = prepare_rehearsal(
    parse_contract(old_schema),
    parse_contract(new_schema),
    migration,
  )
  apply_batch(plan, records, include_values)
}

///|
priv struct PreviewPath {
  checkpoint : Json
  window : Int32
  distance : Int32
}

///|
priv enum PreviewTask {
  PreviewObjectTask(Map[String, Json], Map[String, Json], PreviewPath)
  PreviewObjectBuildTask(Map[String, Json], Map[String, Json], PreviewPath)
  PreviewArrayTask(Array[Json], Array[Json], PreviewPath, Int32)
}

///|
/// Detach nested arrays and objects from the input before returning a preview.
fn detach_preview_fields(fields : Map[String, Json]) -> Bool {
  let tasks : Array[PreviewTask] = []
  let mut failed = false
  let copy_child = fn(value : Json, path : PreviewPath) -> Json? {
    let mut first_child = 0
    match value {
      Object(source) if source.is_empty() =>
        return Some(Json::object(Map([], capacity=0)))
      Array(source) if source.is_empty() => return Some(Json::array([]))
      Array(source) => {
        while first_child < source.length() {
          if source[first_child] is (Array(_) | Object(_)) {
            break
          }
          first_child += 1
        }
        if first_child == source.length() {
          return Some(Json::array(source.copy()))
        }
      }
      _ => ()
    }
    let repeats = match (value, path.checkpoint) {
      (Object(source), Object(active)) => physical_equal(active, source)
      (Array(source), Array(active)) => physical_equal(active, source)
      _ => false
    }
    if repeats {
      return None
    }
    let distance = path.distance + 1
    let next_path = if distance >= path.window {
      {
        checkpoint: value,
        window: if path.window == 0 {
          1
        } else if path.window <= 1073741823 {
          path.window * 2
        } else {
          2147483647
        },
        distance: 0,
      }
    } else {
      { checkpoint: path.checkpoint, window: path.window, distance, }
    }
    match value {
      Object(source) =>
        if source.capacity() / 4 <= source.length() {
          let target = source.copy()
          tasks.push(PreviewObjectTask(source, target, next_path))
          Some(Json::object(target))
        } else {
          let target : Map[String, Json] = Map([], capacity=source.length())
          tasks.push(PreviewObjectBuildTask(source, target, next_path))
          Some(Json::object(target))
        }
      Array(source) => {
        let target = source.copy()
        tasks.push(PreviewArrayTask(source, target, next_path, first_child))
        Some(Json::array(target))
      }
      _ => Some(value)
    }
  }
  let root_path = { checkpoint: Json::null(), window: 0, distance: 0, }
  fields.each((name, value) => {
    match value {
      Object(_) | Array(_) =>
        match copy_child(value, root_path) {
          Some(copied) => fields[name] = copied
          None => failed = true
        }
      _ => ()
    }
  })
  while !failed && tasks.pop() is Some(task) {
    match task {
      PreviewObjectTask(source, target, path) =>
        source.each((name, value) => {
          match value {
            Object(_) | Array(_) =>
              match copy_child(value, path) {
                Some(copied) => target[name] = copied
                None => failed = true
              }
            _ => ()
          }
        })
      PreviewObjectBuildTask(source, target, path) =>
        source.each((name, value) => {
          match value {
            Object(_) | Array(_) =>
              match copy_child(value, path) {
                Some(copied) => target[name] = copied
                None => failed = true
              }
            _ => target[name] = value
          }
        })
      PreviewArrayTask(source, target, path, first_child) =>
        for index in first_child..<source.length() {
          let value = source[index]
          match value {
            Object(_) | Array(_) =>
              match copy_child(value, path) {
                Some(copied) => target[index] = copied
                None => failed = true
              }
            _ => ()
          }
        }
    }
  }
  !failed
}

///|
fn preview_keys_sorted(record : Map[String, Json]) -> Bool {
  let keys = record.keys()
  guard keys.next() is Some(first) else { return true }
  let mut previous = first
  while keys.next() is Some(name) {
    if previous > name {
      return false
    }
    previous = name
  }
  true
}

///|
fn keys_match_preview_order(
  record : Map[String, Json],
  names : Array[String],
) -> Bool {
  if record.length() != names.length() {
    return false
  }
  let mut index = 0
  record.each((key, _) => {
    if index >= 0 {
      if key == names.unsafe_get(index) {
        index += 1
      } else {
        index = -1
      }
    }
  })
  index >= 0
}

///|
fn domains_equal(left : Domain, right : Domain) -> Bool {
  match (left, right) {
    (Integer(low, high), Integer(other_low, other_high)) =>
      low == other_low && high == other_high
    (Text(None), Text(None)) => true
    (Text(Some(first)), Text(Some(second))) => {
      let values = first.sorted
      let others = second.sorted
      if values.length() != others.length() {
        return false
      }
      for index, value in values {
        if value != others.unsafe_get(index) {
          return false
        }
      }
      true
    }
    (Flag, Flag) => true
    _ => false
  }
}

///|
fn same_field_shape(left : Field, right : Field) -> Bool {
  left.required == right.required &&
  left.nullable == right.nullable &&
  domains_equal(left.domain, right.domain)
}

///|
fn same_contract_shape(left : Contract, right : Contract) -> Bool {
  if left.open != right.open || left.ordered.length() != right.ordered.length() {
    return false
  }
  for index, (name, field) in left.ordered {
    let (other_name, other_field) = right.ordered.unsafe_get(index)
    if name != other_name || !same_field_shape(field, other_field) {
      return false
    }
  }
  true
}

///|
priv struct BatchNameCache {
  mut entry : (Array[String], Array[String])?
  mut disabled : Bool
  mut direct : Bool
}

///|
fn BatchNameCache::fallback_names(
  self : BatchNameCache,
  original : Map[String, Json],
) -> Array[String] {
  if !self.disabled {
    match self.entry {
      Some((raw, sorted)) => {
        if raw.length() == original.length() &&
          keys_match_preview_order(original, raw) {
          return sorted
        }
        self.disabled = true
        self.entry = None
        self.direct = false
      }
      None => ()
    }
  }
  let keys = original.keys().to_array()
  if self.disabled || keys.length() < 32 {
    if keys.length() > 1 {
      keys.sort()
    }
    return keys
  }
  let raw = keys.copy()
  if keys.length() > 1 {
    keys.sort()
  }
  self.direct = keys_match_preview_order(original, keys)
  self.entry = Some((raw, keys))
  keys
}

///|
fn sparse_is_noop(
  original : Map[String, Json],
  affected_names : Array[String],
  has_drops : Bool,
  drops : Map[String, Bool],
  numbers : Map[String, NumberConversion],
  remaps : Map[String, Map[String, Json]],
  null_replacement_names : Array[String],
  default_names : Array[String],
) -> Bool {
  for name in affected_names {
    if has_drops && drops.contains(name) {
      return false
    }
    match original.get(name) {
      Some(value) =>
        match value {
          Number(_, repr~) =>
            match numbers.get(name) {
              Some(Multiply(factor)) =>
                if factor != 1 || repr is Some(_) {
                  return false
                }
              Some(Divide(divisor)) =>
                if divisor != 1 || repr is Some(_) {
                  return false
                }
              None => ()
            }
          String(label) =>
            match remaps.get(name) {
              Some(choices) => if choices.get(label) is Some(_) { return false }
              None => ()
            }
          _ => ()
        }
      None => ()
    }
  }
  for name in null_replacement_names {
    if original.get(name) is Some(Null) {
      return false
    }
  }
  for name in default_names {
    if original.get(name) is None {
      return false
    }
  }
  true
}

///|
fn complete_transfers(
  fields : Array[(String, Field)],
  renames : Map[String, String],
  drops : Map[String, Bool],
) -> Array[(String, Field, String?)]? {
  let seen : Map[String, Bool] = Map([], capacity=fields.length())
  let transfers : Array[(String, Field, String?)] = Array(
    capacity=fields.length(),
  )
  for (name, field) in fields {
    if drops.contains(name) {
      transfers.push((name, field, None))
      continue
    }
    let to = renames.get(name).unwrap_or(name)
    if seen.contains(to) {
      return None
    }
    seen[to] = true
    transfers.push((name, field, Some(to)))
  }
  Some(transfers)
}

///|
fn transfer_valid_record(
  original : Map[String, Json],
  transfers : Array[(String, Field, String?)],
  count : Int32,
) -> Json? {
  let result : Map[String, Json] = Map([], capacity=count)
  for (from, field, destination) in transfers {
    guard original.get(from) is Some(value) && accepts_value(field, value) else {
      return None
    }
    if destination is Some(to) {
      result[to] = value
    }
  }
  Some(Json::object(result))
}

///|
priv struct SparseTargetCheck {
  fields : Array[(String, Field)]
}

///|
fn sparse_target_issues(
  check : SparseTargetCheck,
  original : Map[String, Json],
  numbers : Map[String, NumberConversion],
) -> Array[Violation]? {
  let mut issues : Array[Violation]? = None
  for (name, field) in check.fields {
    let mut reason = ""
    match original.get(name) {
      None => if field.required { reason = "required" }
      Some(value) => {
        let migrated = match value {
          Number(raw, repr~) =>
            match numbers.get(name) {
              Some(Multiply(factor)) =>
                if factor == 1 && repr is None {
                  value
                } else {
                  Json::number(raw.to_int().to_double() * factor.to_double())
                }
              _ => value
            }
          _ => value
        }
        if !accepts_value(field, migrated) {
          reason = "value_outside_domain"
        }
      }
    }
    if !reason.is_empty() {
      let violation : Violation = { field: name, reason, }
      match issues {
        None => {
          let list : Array[Violation] = []
          list.push(violation)
          issues = Some(list)
        }
        Some(list) => list.push(violation)
      }
    }
  }
  issues
}

///|
fn apply_batch(
  plan : Rehearsal,
  records : Array[Json],
  include_values : Bool,
) -> (Json, Bool) raise ContractError {
  let {
    source,
    target,
    rules,
    default_names,
    affected_names,
    rewrite_fields,
    null_replacement_names,
    diagnostic_names,
    complete_source_names,
    ordered_source_names,
    unchanged_target,
    migrated_target,
  } = plan
  let {
    renames,
    merge_equal_renames,
    defaults,
    null_replacements,
    drops,
    remaps,
    numbers,
  } = rules
  let has_renames = !renames.is_empty()
  let has_drops = !drops.is_empty()
  let rewrite_count = rewrite_fields.length()
  let has_numbers = !numbers.is_empty()
  let mut multiply_only = has_numbers
  if multiply_only {
    for conversion in numbers.values() {
      match conversion {
        Multiply(_) => ()
        Divide(_) => multiply_only = false
      }
    }
  }
  let cache_open_names = include_values && source.open && records.length() >= 8
  let mut name_cache : BatchNameCache? = None
  let has_remaps = !remaps.is_empty()
  let sparse_target : SparseTargetCheck? = if include_values &&
    multiply_only &&
    !has_drops &&
    !has_remaps &&
    null_replacement_names.is_empty() &&
    default_names.is_empty() {
    match migrated_target {
      Some(projected) if !projected.ordered.is_empty() =>
        Some({ fields: projected.ordered, })
      _ => None
    }
  } else {
    None
  }
  let transfers = if has_renames &&
    records.length() >= 8 &&
    !source.open &&
    !has_numbers &&
    !has_remaps &&
    null_replacement_names.is_empty() &&
    default_names.is_empty() {
    complete_transfers(source.ordered, renames, drops)
  } else {
    None
  }
  let ordered_rewrite = match complete_source_names {
    Some(names) => {
      let flags = FixedArray::make(names.length(), false)
      for index, name in names {
        flags[index] = rewrite_fields.contains(name)
      }
      flags
    }
    None => FixedArray::make(0, false)
  }
  let mut identity_kinds = true
  let ordered_numbers : FixedArray[NumberConversion?] = match
    complete_source_names {
    Some(names) if has_numbers => {
      let conversions = FixedArray::make(names.length(), None)
      for index, name in names {
        let conversion = numbers.get(name)
        conversions[index] = conversion
        match conversion {
          Some(Multiply(factor)) => if factor != 1 { identity_kinds = false }
          Some(Divide(divisor)) => if divisor != 1 { identity_kinds = false }
          None => ()
        }
      }
      conversions
    }
    _ => FixedArray::make(0, None)
  }
  let ordered_kinds : FixedArray[Int32] = match complete_source_names {
    Some(names) if has_numbers => {
      let kinds = FixedArray::make(names.length(), 0)
      for index, conversion in ordered_numbers {
        kinds[index] = match conversion {
          Some(Multiply(factor)) => if factor == 1 { 1 } else { 2 }
          Some(Divide(divisor)) => if divisor == 1 { 1 } else { 2 }
          None => 0
        }
      }
      kinds
    }
    _ => FixedArray::make(0, 0)
  }
  let mut passed = 0
  let mut preview_failed = false
  let affected_half = affected_names.length() / 2
  let identical_contract = same_contract_shape(source, target)
  let entries = records.mapi((i, record) => {
    let transferred = if transfers is Some(entries) &&
      record is Object(input) &&
      input.length() == entries.length() {
      transfer_valid_record(
        input,
        entries,
        (entries.length() - drops.length()).max(0),
      )
    } else {
      None
    }
    let (source_issues, source_ordered) = if transferred is Some(_) {
      ([], false)
    } else {
      validate_detailed(source, record)
    }
    if source_issues.length() > 0 {
      return check_entry("source_rejected", i, violations_json(source_issues))
    }
    let mut values_changed = false
    guard record is Object(original) else {
      abort("validated record must be an object")
    }
    let mut has_affected_field = false
    let mut target_prechecked = false
    if original.length() < affected_half {
      for name in original.keys() {
        if rewrite_fields.get(name) is Some(true) {
          has_affected_field = true
          break
        }
      }
    } else {
      for name in affected_names {
        if original.contains(name) {
          has_affected_field = true
          break
        }
      }
    }
    let needs_migration = has_affected_field ||
      (
        !default_names.is_empty() &&
        default_names.any(name => !original.contains(name))
      ) ||
      (
        !null_replacement_names.is_empty() &&
        null_replacement_names.any(name => original.get(name) is Some(Null))
      )
    let updated = if transferred is Some(result) {
      values_changed = true
      result
    } else if !include_values && !needs_migration {
      record
    } else if !needs_migration &&
      original.capacity() / 4 <= original.length() &&
      (match complete_source_names {
        Some(names) =>
          names.length() >= 16 &&
          names.length() == original.length() &&
          (source_ordered || keys_match_preview_order(original, names))
        None =>
          target.open &&
          name_cache is None &&
          (!cache_open_names || original.length() < 32) &&
          preview_keys_sorted(original)
      }) {
      Json::object(original.copy())
    } else {
      let complete_order = match complete_source_names {
        Some(names) if names.length() == original.length() => Some(names)
        _ => None
      }
      let mut names_trusted = false
      let original_names = if !include_values &&
        target.open &&
        diagnostic_names.length() < original.length() {
        if complete_order is Some(_) {
          diagnostic_names
        } else {
          let selected : Array[String] = []
          for name in diagnostic_names {
            if original.contains(name) {
              selected.push(name)
            }
          }
          selected
        }
      } else if complete_order is Some(names) {
        names_trusted = source_ordered
        names
      } else if source_ordered {
        names_trusted = true
        ordered_source_names
      } else if cache_open_names &&
        (original.length() >= 32 || name_cache is Some(_)) {
        let cache : BatchNameCache = match name_cache {
          Some(cache) => cache
          None => {
            let cache : BatchNameCache = {
              entry: None,
              disabled: false,
              direct: false,
            }
            name_cache = Some(cache)
            cache
          }
        }
        let names = cache.fallback_names(original)
        names_trusted = cache.direct
        names
      } else {
        let names = original.keys().to_array()
        names.sort()
        names
      }
      let capacity = (original_names.length() - drops.length()).max(0)
      let reuse_order = !needs_migration &&
        (names_trusted || keys_match_preview_order(original, original_names)) &&
        original.capacity() / 4 <= original.length()
      let sparse_copy = needs_migration &&
        !has_renames &&
        original.length() == original_names.length() &&
        original.capacity() / 4 <= capacity &&
        affected_names.length() + null_replacement_names.length() <
        original.length() / 2 &&
        (names_trusted || keys_match_preview_order(original, original_names))
      let rewrite_shape = rewrite_count >= original_names.length() &&
        !has_renames &&
        !has_drops &&
        !sparse_copy &&
        complete_order is Some(_) &&
        original_names.length() == source.ordered.length() &&
        !has_remaps &&
        null_replacement_names.is_empty() &&
        default_names.is_empty()
      let mut rewrite_ordered = false
      let mut rewrite_noop = false
      if rewrite_shape {
        let mut order_ok = true
        let mut value_ok = true
        let mut index = 0
        if source_ordered {
          if !has_numbers || identity_kinds {
            if has_numbers {
              original.each((_, value) => {
                if value is Number(_, repr~) {
                  if repr is Some(_) {
                    value_ok = false
                  }
                }
                index += 1
              })
            } else {
              index = original.length()
            }
          } else {
            original.each((_, value) => {
              if value_ok && has_numbers {
                if value is Number(_, repr~) {
                  let kind = ordered_kinds.unsafe_get(index)
                  if kind == 2 || (kind == 1 && repr is Some(_)) {
                    value_ok = false
                  }
                }
              }
              index += 1
            })
          }
        } else {
          original.each((name, value) => {
            if order_ok {
              if name == original_names.unsafe_get(index) {
                if value_ok && has_numbers {
                  if value is Number(_, repr~) {
                    let kind = ordered_kinds.unsafe_get(index)
                    if kind == 2 || (kind == 1 && repr is Some(_)) {
                      value_ok = false
                    }
                  }
                }
                index += 1
              } else {
                order_ok = false
              }
            }
          })
        }
        rewrite_ordered = order_ok && index == original_names.length()
        rewrite_noop = rewrite_ordered && value_ok
      }
      let rewrite_base = rewrite_ordered ||
        (
          rewrite_count >= original_names.length() &&
          !has_renames &&
          !has_drops &&
          !sparse_copy &&
          (names_trusted || keys_match_preview_order(original, original_names))
        )
      let mut rewrite_copy = false
      let sparse_noop = sparse_copy &&
        sparse_is_noop(
          original, affected_names, has_drops, drops, numbers, remaps, null_replacement_names,
          default_names,
        )
      if sparse_copy &&
        !sparse_noop &&
        sparse_target is Some(check) &&
        original.length() > check.fields.length() {
        if sparse_target_issues(check, original, numbers) is Some(issues) {
          return check_entry("target_rejected", i, violations_json(issues))
        }
        target_prechecked = true
      }
      let changed : Map[String, Json] = if sparse_noop || rewrite_noop {
        if include_values {
          original.copy()
        } else {
          original
        }
      } else if sparse_copy {
        if !include_values && migrated_target is Some(projected) {
          Map([], capacity=projected.fields.length())
        } else {
          original.copy()
        }
      } else if reuse_order {
        original.copy()
      } else if rewrite_base && !rewrite_noop {
        rewrite_copy = true
        original.copy()
      } else {
        Map([], capacity~)
      }
      if needs_migration && !(sparse_copy && sparse_noop) && !rewrite_noop {
        if sparse_copy {
          for name in affected_names {
            if has_drops && drops.contains(name) {
              changed.remove(name)
              values_changed = true
              continue
            }
            match original.get(name) {
              Some(value) =>
                match value {
                  Number(raw, repr~) =>
                    match numbers.get(name) {
                      Some(Multiply(factor)) =>
                        if factor == 1 && repr is None {
                          ()
                        } else {
                          changed[name] = Json::number(
                            raw.to_int().to_double() * factor.to_double(),
                          )
                          values_changed = true
                        }
                      Some(Divide(divisor)) => {
                        let n = raw.to_int()
                        if n % divisor != 0 {
                          return check_entry(
                            "inexact_division",
                            i,
                            Json::string(name),
                          )
                        }
                        if divisor == 1 && repr is None {
                          ()
                        } else {
                          changed[name] = Json::number(
                            (n / divisor).to_double(),
                          )
                          values_changed = true
                        }
                      }
                      None => ()
                    }
                  String(label) =>
                    match remaps.get(name) {
                      Some(choices) =>
                        match choices.get(label) {
                          Some(migrated) => {
                            changed[name] = migrated
                            values_changed = true
                          }
                          None => ()
                        }
                      None => ()
                    }
                  _ => ()
                }
              None => ()
            }
          }
          for name in null_replacement_names {
            if original.get(name) is Some(Null) {
              changed[name] = null_replacements[name]
              values_changed = true
            }
          }
          for name in default_names {
            if changed.get(name) is None &&
              (
                include_values ||
                original.get(name) is None ||
                (has_drops && drops.contains(name))
              ) {
              changed[name] = defaults[name]
              values_changed = true
            }
          }
          if !include_values && migrated_target is Some(projected) {
            for (name, _) in projected.ordered {
              if changed.get(name) is None {
                match original.get(name) {
                  Some(value) => changed[name] = value
                  None => ()
                }
              }
            }
          }
        } else {
          let skip_unrelated = rewrite_count * 2 < original_names.length()
          let ordered_flags = complete_order is Some(_) &&
            original_names.length() == source.ordered.length()
          let rewrite_table = ordered_rewrite
          let number_table = ordered_numbers
          if rewrite_copy && ordered_flags {
            let mut index = 0
            let mut failure : Json? = None
            original.each((name, value) => {
              if index >= 0 {
                let migrated = match value {
                  Null => null_replacements.get(name).unwrap_or(value)
                  Number(raw, repr~) if has_numbers =>
                    match number_table.unsafe_get(index) {
                      Some(Multiply(factor)) =>
                        if factor == 1 && repr is None {
                          value
                        } else {
                          Json::number(
                            raw.to_int().to_double() * factor.to_double(),
                          )
                        }
                      Some(Divide(divisor)) => {
                        let n = raw.to_int()
                        if n % divisor != 0 {
                          failure = Some(
                            check_entry(
                              "inexact_division",
                              i,
                              Json::string(name),
                            ),
                          )
                          index = -1
                          value
                        } else if divisor == 1 && repr is None {
                          value
                        } else {
                          Json::number((n / divisor).to_double())
                        }
                      }
                      None => value
                    }
                  String(label) =>
                    match remaps.get(name) {
                      Some(choices) => choices.get(label).unwrap_or(value)
                      None => value
                    }
                  _ => value
                }
                if index >= 0 {
                  if !physical_equal(migrated, value) {
                    changed[name] = migrated
                    values_changed = true
                  }
                  index += 1
                }
              }
            })
            match failure {
              Some(report) => return report
              None => ()
            }
          } else {
            for index, name in original_names {
              let rewrite = if ordered_flags {
                rewrite_table.unsafe_get(index)
              } else {
                rewrite_fields.contains(name)
              }
              if skip_unrelated && !rewrite {
                changed[name] = original[name]
                continue
              }
              if has_drops && drops.contains(name) {
                continue
              }
              let to = if has_renames {
                renames.get(name).unwrap_or(name)
              } else {
                name
              }
              let previous = if has_renames { changed.get(to) } else { None }
              if previous is Some(_) && !merge_equal_renames {
                return check_entry("rename_collision", i, Json::string(to))
              }
              let value = original[name]
              let migrated = match value {
                Null => null_replacements.get(to).unwrap_or(value)
                Number(raw, repr~) => {
                  let conversion = if has_numbers {
                    if ordered_flags {
                      number_table.unsafe_get(index)
                    } else {
                      numbers.get(name)
                    }
                  } else {
                    None
                  }
                  match conversion {
                    Some(Multiply(factor)) =>
                      if factor == 1 && repr is None {
                        value
                      } else {
                        Json::number(
                          raw.to_int().to_double() * factor.to_double(),
                        )
                      }
                    Some(Divide(divisor)) => {
                      let n = raw.to_int()
                      if n % divisor != 0 {
                        return check_entry(
                          "inexact_division",
                          i,
                          Json::string(to),
                        )
                      }
                      if divisor == 1 && repr is None {
                        value
                      } else {
                        Json::number((n / divisor).to_double())
                      }
                    }
                    None => value
                  }
                }
                String(label) => {
                  let choices_map = if has_remaps {
                    remaps.get(name)
                  } else {
                    None
                  }
                  match choices_map {
                    Some(choices) => choices.get(label).unwrap_or(value)
                    None => value
                  }
                }
                _ => value
              }
              if previous is Some(existing) {
                let field = target.fields[to]
                if !accepts_value(field, existing) ||
                  !accepts_value(field, migrated) ||
                  existing != migrated {
                  return check_entry("rename_collision", i, Json::string(to))
                }
              } else if !(rewrite_copy && physical_equal(migrated, value)) {
                changed[to] = migrated
                values_changed = true
              }
            }
          }
          for name in default_names {
            if changed.get(name) is None {
              changed[name] = defaults[name]
              values_changed = true
            }
          }
        }
      } else if !reuse_order && !sparse_noop && !rewrite_noop {
        for name in original_names {
          changed[name] = original[name]
        }
      }
      if !include_values &&
        !values_changed &&
        (reuse_order || sparse_copy || rewrite_copy || rewrite_noop) {
        record
      } else {
        Json::object(changed)
      }
    }
    let target_issues = if !needs_migration &&
      unchanged_target is Some(projected) {
      validate(projected, record)
    } else if needs_migration && migrated_target is Some(projected) {
      if target_prechecked || projected.ordered.is_empty() {
        []
      } else {
        validate(projected, updated)
      }
    } else if identical_contract && !values_changed {
      []
    } else {
      validate(target, updated)
    }
    if !target_issues.is_empty() {
      return check_entry("target_rejected", i, violations_json(target_issues))
    }
    passed += 1
    let details = if include_values {
      if source.open && target.open && updated is Object(fields) {
        if !detach_preview_fields(fields) {
          preview_failed = true
        }
      }
      updated
    } else {
      Json::null()
    }
    check_entry("ready", i, details)
  })
  if preview_failed {
    raise ContractError("preview cannot copy cyclic JSON")
  }
  let record_count = records.length()
  let all_ready = passed == record_count
  (
    Json::object(
      Map([
        ("ready", Json::boolean(all_ready)),
        ("passed", Json::number(passed.to_double())),
        ("total", Json::number(records.length().to_double())),
        ("records", Json::array(entries)),
      ]),
    ),
    all_ready,
  )
}

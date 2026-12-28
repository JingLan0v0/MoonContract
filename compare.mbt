///|
pub(all) struct Finding {
  field : String
  reason : String
  witness : Json
}

///|
fn sample(domain : Domain) -> Json {
  match domain {
    Integer(low, _) => Json::number(low.to_double())
    Text(Some(values)) => Json::string(values.sorted[0])
    Text(None) => Json::string("")
    Flag => Json::boolean(false)
  }
}

///|
fn outside_enum(values : EnumValues) -> Json {
  let mut s = ""
  while values.contains(s) {
    s = s + "x"
  }
  Json::string(s)
}

///|
fn difference(source_field : Field, target_field : Field) -> Json? {
  if source_field.nullable && !target_field.nullable {
    return Some(Json::null())
  }
  match (source_field.domain, target_field.domain) {
    (Integer(low, high), Integer(target_low, target_high)) =>
      if low < target_low || low > target_high {
        Some(Json::number(low.to_double()))
      } else if high > target_high {
        Some(Json::number(high.to_double()))
      } else {
        None
      }
    (Flag, Flag) | (Text(_), Text(None)) => None
    (Text(None), Text(Some(allowed))) => Some(outside_enum(allowed))
    (Text(Some(old)), Text(Some(new))) => {
      let values = old.sorted
      let allowed = new.sorted
      if physical_equal(values, allowed) {
        return None
      }
      if values.length() * 5 <= allowed.length() {
        for value in values {
          if !new.contains(value) {
            return Some(Json::string(value))
          }
        }
        return None
      }
      let mut j = 0
      let allowed_length = allowed.length()
      for value in values {
        if j < allowed_length && allowed.unsafe_get(j) == value {
          j += 1
          continue
        }
        while j < allowed_length {
          let candidate = allowed.unsafe_get(j)
          if candidate > value {
            return Some(Json::string(value))
          }
          if candidate == value {
            break
          }
          j += 1
        }
        if j == allowed_length {
          return Some(Json::string(value))
        }
        j += 1
      }
      None
    }
    (source, _) => Some(sample(source))
  }
}

///|
fn required_record(source : Contract) -> Map[String, Json] {
  if source.witness_template is Some(record) {
    return record
  }
  let required_count = source.required_fields.length()
  let capacity = if !source.open && source.fields.length() == required_count {
    required_count.max(1)
  } else {
    required_count + 1
  }
  let record : Map[String, Json] = Map([], capacity~)
  for (name, field) in source.required_fields {
    record[name] = sample(field.domain)
  }
  source.witness_template = Some(record)
  record
}

///|
fn witness(base : Map[String, Json]) -> Json {
  Json::object(base.copy())
}

///|
fn witness_extra(base : Map[String, Json], name : String, value : Json) -> Json {
  let record = base.copy()
  record[name] = value
  Json::object(record)
}

///|
/// Check inclusion: every record admitted by source must be admitted by target.
/// Each finding carries a record admitted by source and rejected by target.
pub fn compare(source : Contract, target : Contract) -> Array[Finding] {
  if physical_equal(source, target) {
    return []
  }
  let base = required_record(source)
  let findings : Array[Finding] = []
  let retired : Array[(String, Field)] = []
  let source_ordered = source.ordered
  let target_open = target.open
  let source_open = source.open
  let source_count = source_ordered.length()
  let mut cursor = 0
  for (name, next) in target.ordered {
    let mut previous : Field? = None
    if cursor < source_count && source_ordered.unsafe_get(cursor).0 == name {
      previous = Some(source_ordered.unsafe_get(cursor).1)
      cursor += 1
    } else {
      while cursor < source_count {
        let entry = source_ordered.unsafe_get(cursor)
        if entry.0 == name {
          previous = Some(entry.1)
          cursor += 1
          break
        }
        if entry.0 > name {
          break
        }
        if !target_open {
          retired.push(entry)
        }
        cursor += 1
      }
    }
    if next.required {
      match previous {
        Some(field) =>
          if !field.required {
            findings.push({
              field: name,
              reason: "new_required",
              witness: witness(base),
            })
          }
        None =>
          findings.push({
            field: name,
            reason: "new_required",
            witness: witness(base),
          })
      }
    }
    match previous {
      Some(field) => {
        let narrowed = if field.nullable && !next.nullable {
          Some(Json::null())
        } else {
          match (field.domain, next.domain) {
            (Integer(low, high), Integer(target_low, target_high)) =>
              if low < target_low || low > target_high {
                Some(Json::number(low.to_double()))
              } else if high > target_high {
                Some(Json::number(high.to_double()))
              } else {
                None
              }
            _ => difference(field, next)
          }
        }
        if narrowed is Some(value) {
          findings.push({
            field: name,
            reason: "narrowed_domain",
            witness: witness_extra(base, name, value),
          })
        }
      }
      None if source_open => {
        let rejected = if next.nullable {
          Json::array([])
        } else {
          Json::null()
        }
        findings.push({
          field: name,
          reason: "previously_unrestricted",
          witness: witness_extra(base, name, rejected),
        })
      }
      None => ()
    }
  }
  if !target_open {
    for index in cursor..<source_count {
      retired.push(source_ordered.unsafe_get(index))
    }
    for (name, field) in retired {
      findings.push({
        field: name,
        reason: "removed_field",
        witness: witness_extra(base, name, sample(field.domain)),
      })
    }
    if source_open {
      let mut extra = "_extra"
      let mut i = 0
      while source.fields.contains(extra) || target.fields.contains(extra) {
        extra = "_extra" + i.to_string()
        i += 1
      }
      findings.push({
        field: extra,
        reason: "closed_record",
        witness: witness_extra(base, extra, Json::null()),
      })
    }
  }
  findings
}

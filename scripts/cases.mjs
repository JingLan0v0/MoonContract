import assert from 'node:assert/strict';

export function verify({ check, file, fixture }) {
  assert.deepEqual(file('add-optional', 0), { compatible: true, findings: [] });
  const breaking = file('tighten', 1);
  const { source, target } = fixture('tighten');
  assert.deepEqual(breaking.findings.map(f => f.reason), ['narrowed_domain', 'narrowed_domain', 'new_required']);
  for (const { witness } of breaking.findings) {
    assert.equal(check({ mode: 'validate', contract: source, record: witness }).valid, true);
    assert.equal(check({ mode: 'validate', contract: target, record: witness }, 1).valid, false);
  }
  const rolling = file('rolling-upgrade', 1);
  assert.equal(rolling.source_to_target.compatible, true);
  assert.equal(rolling.target_to_source.compatible, false);
  assert.equal(rolling.target_to_source.findings[0].field, 'alias');
  assert.equal(file('check-config', 0).valid, true);
  const open = check({
    mode: 'compare', source: { open: true, fields: {} }, target: { fields: { b: { type: 'bool' } } },
  }, 1);
  assert.deepEqual(open.findings.map(f => f.reason), ['previously_unrestricted', 'closed_record']);
  const invalid = check({ mode: 'validate', contract: { fields: { a: { type: 'string', min: 1 } } }, record: {} }, 2);
  assert.match(invalid, /unknown key min/);
  return { fixtureFiles: 4, replayedWitnesses: breaking.findings.length, openRecordFindings: open.findings.length };
}

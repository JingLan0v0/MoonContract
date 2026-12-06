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
  const modeContract = allowed => ({ fields: { mode: { type: 'string', allowed } } });
  const manyChoices = modeContract([
    ...Array.from({ length: 30 }, (_, i) => 'node-' + String(i).padStart(2, '0')),
    'é', '',
  ]);
  assert.deepEqual(check({ mode: 'compare', source: modeContract(['é', '']), target: manyChoices }),
    { compatible: true, findings: [] });
  const uncommon = modeContract(['é', '', 'é']);
  const difference = check({ mode: 'compare', source: uncommon, target: manyChoices }, 1);
  assert.deepEqual(difference.findings, [{
    field: 'mode', reason: 'narrowed_domain', witness: { mode: 'é' },
  }]);
  assert.equal(check({ mode: 'validate', contract: uncommon, record: difference.findings[0].witness }).valid, true);
  assert.equal(check({ mode: 'validate', contract: manyChoices, record: difference.findings[0].witness }, 1).valid, false);
  const integer = (min, max) => ({ type: 'int', min, max });
  const text = { type: 'string' };
  const flag = { type: 'bool' };
  const mixedDomains = [
    ['above', integer(4, 7), integer(0, 3), 4],
    ['below', integer(-9, -7), integer(-5, -1), -9],
    ['both_ends', integer(-8, 8), integer(-4, 4), -8],
    ['upper_end', integer(-4, 8), integer(-4, 4), 8],
    ['equal', integer(-3, -3), integer(-3, -3)],
    ['flag', flag, flag],
    ['enum_wider', { ...text, allowed: ['eu'] }, text],
    ['free_text', text, text],
    ['missing_empty', text, { ...text, allowed: ['x'] }, ''],
    ['missing_run', text, { ...text, allowed: ['', 'x', 'xx'] }, 'xxx'],
    ['null_first', { ...flag, nullable: true }, integer(0, 9), null],
    ['type_change', flag, { ...text, nullable: true }, false],
  ];
  const mixedSource = { fields: Object.fromEntries(mixedDomains.map(([name, old]) => [name, old])) };
  const mixedTarget = { fields: Object.fromEntries(mixedDomains.map(([name, , next]) => [name, next])) };
  const mixed = check({ mode: 'compare', source: mixedSource, target: mixedTarget }, 1);
  assert.equal(mixed.findings.length, mixedDomains.filter(row => row.length === 4).length);
  assert.deepEqual(Object.fromEntries(mixed.findings.map(({ field, reason, witness }) => [field, [reason, witness]])),
    Object.fromEntries(mixedDomains.filter(row => row.length === 4)
      .map(([field, , , value]) => [field, ['narrowed_domain', { [field]: value }]])));
  for (const { witness } of mixed.findings) {
    assert.equal(check({ mode: 'validate', contract: mixedSource, record: witness }).valid, true);
    assert.equal(check({ mode: 'validate', contract: mixedTarget, record: witness }, 1).valid, false);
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
  const states = file('rehearse-ready', 0);
  assert.deepEqual([states.passed, states.total, states.ready], [2, 2, true]);
  assert.equal(states.records[0].details.region, 'edge');
  assert.equal(states.records[1].details.region, 'core');
  assert.equal(states.records[0].details.timeout_s, 15);
  const blocked = file('rehearse-blocked', 1);
  assert.deepEqual(blocked.records.map(r => r.outcome), ['ready', 'target_rejected', 'rename_collision', 'source_rejected']);
  assert.equal(blocked.records[1].details[0].field, 'timeout_s');
  assert.equal(blocked.records[2].details, 'timeout_s');
  const recipe = fixture('rehearse-ready');
  assert.match(check({ ...recipe, migration: { defaults: { region: 7 } } }, 2), /default must match/);
  const swap = { fields: { a: { type: 'int', required: true }, b: { type: 'int', required: true } } };
  const swapped = check({ mode: 'rehearse', source: swap, target: swap,
    migration: { rename: { a: 'b', b: 'a' } }, records: [{ a: 1, b: 2 }] });
  assert.deepEqual(swapped.records[0].details, { a: 2, b: 1 });
  const retired = fixture('rehearse-retired-field');
  const retiredReport = file('rehearse-retired-field', 0);
  assert.deepEqual(retiredReport.records.map(row => row.details), [
    { id: 'api', timeout_s: 15, region: 'edge' },
    { id: 'worker', timeout_s: 45, region: 'edge' },
  ]);
  const withoutDrop = check({ ...retired, migration: { ...retired.migration, drop: [] } }, 1);
  assert.deepEqual(withoutDrop.records[0].details, [{ field: 'legacyTracing', reason: 'unknown_field' }]);
  assert.equal(withoutDrop.records[1].outcome, 'ready');
  for (const [drop, message] of [
    [['legacyTracing', 'legacyTracing'], /duplicate drop field/],
    [['notDeclared'], /drop must name a retired source field/],
    [['id'], /drop must name a retired source field/],
    [['timeoutSeconds'], /cannot drop and rename/],
    [null, /drop must be an array/],
  ]) {
    assert.match(check({ ...retired, migration: { ...retired.migration, drop } }, 2), message);
  }
  const logRequest = fixture('rehearse-ci-diagnostics');
  const diagnostic = file('rehearse-ci-diagnostics', 1);
  const { report: _, ...original } = logRequest;
  const full = check(original, 1);
  assert.deepEqual(check({ ...original, report: 'full' }, 1), full);
  assert.deepEqual(diagnostic, {
    ...full,
    records: full.records.map(row => row.outcome === 'ready' ? { ...row, details: null } : row),
  });
  assert.deepEqual(diagnostic.records.map(r => r.outcome),
    ['ready', 'target_rejected', 'rename_collision', 'source_rejected']);
  assert.doesNotMatch(JSON.stringify(diagnostic), /demo-.*?-marker/);
  const ready = check({ ...logRequest, records: logRequest.records.slice(0, 1) });
  assert.deepEqual(ready, { ready: true, passed: 1, total: 1,
    records: [{ index: 0, outcome: 'ready', details: null }] });
  for (const report of ['missing', null, false]) {
    assert.match(check({ ...original, report }, 2), /report must be full or diagnostics/);
  }
  const profiles = fixture('rehearse-remap-enum');
  const remapped = file('rehearse-remap-enum', 1);
  assert.deepEqual([remapped.passed, remapped.total, remapped.ready], [3, 4, false]);
  assert.deepEqual(remapped.records.slice(0, 3).map(row => row.details),
    [{ profile: 'balanced' }, { profile: 'quiet' }, { profile: 'quiet' }]);
  assert.deepEqual(remapped.records[3].details, [{ field: 'profile', reason: 'value_outside_domain' }]);
  assert.equal(check({ ...profiles, records: [{ mode: 'unknown' }] }, 1).records[0].outcome, 'source_rejected');
  const sameField = { ...profiles, target: { fields: { mode: profiles.target.fields.profile } },
    migration: { remap: profiles.migration.remap }, records: [{ mode: 'fast' }] };
  assert.deepEqual(check(sameField).records[0].details, { mode: 'balanced' });
  for (const [remap, message] of [
    [{ missing: { fast: 'balanced' } }, /remap must name a retained or renamed source field/],
    [{ mode: { unknown: 'balanced' } }, /remap key must be a valid source choice/],
    [{ mode: { fast: 'deprecated' } }, /remap value must be a valid target choice/],
    [{ mode: { fast: 8 } }, /remap value must be a valid target choice/],
    [{ mode: {} }, /remap field must contain 1..32 choices/],
    [null, /remap must be an object/],
  ]) {
    assert.match(check({ ...profiles, migration: { ...profiles.migration, remap } }, 2), message);
  }
  assert.match(check({ ...profiles, target: { fields: {} }, migration: {
    drop: ['mode'], remap: profiles.migration.remap,
  } }, 2), /cannot drop and remap/);
  const units = fixture('rehearse-scale-integer');
  const converted = file('rehearse-scale-integer', 1);
  assert.deepEqual([converted.passed, converted.total, converted.ready], [4, 5, false]);
  const details = converted.records.map(row => row.details);
  assert.deepEqual(details, [{ offset_ms: -3000 }, { offset_ms: 0 }, { offset_ms: 3000 },
    [{ field: 'offset_ms', reason: 'value_outside_domain' }], { offset_ms: 500 }]);
  const high = check({ ...units, records: [{ offsetSeconds: 1000000 }],
    migration: { ...units.migration, scale: { offsetSeconds: 1000000 } } }, 1);
  assert.deepEqual(high.records[0].details, details[3]);
  const sameName = check({ ...units, target: { fields: { offsetSeconds: { type: 'int' } } },
    migration: { scale: { offsetSeconds: 1000 } }, records: [{ offsetSeconds: 1000 }] });
  assert.deepEqual(sameName.records[0].details, { offsetSeconds: 1000000 });
  for (const scale of [0, -1, 1.5, 1000001, '1000']) {
    assert.match(check({ ...units, migration: {
      ...units.migration, scale: { offsetSeconds: scale },
    } }, 2), /scale factor must be an integer/);
  }
  assert.match(check({ ...units, migration: { scale: { unknown: 2 } } }, 2), /scale must link integer fields/);
  assert.match(check({ ...units, target: { fields: { offset_ms: { type: 'string' } } },
    migration: { rename: units.migration.rename, scale: units.migration.scale },
  }, 2), /scale must link integer fields/);
  assert.match(check({ ...units, target: { fields: {} }, migration: {
    drop: ['offsetSeconds'], scale: units.migration.scale,
  } }, 2), /cannot drop and scale/);
  const divided = fixture('rehearse-divide-integer');
  const division = file('rehearse-divide-integer', 1);
  assert.deepEqual([division.passed, division.total, division.ready], [4, 7, false]);
  assert.deepEqual(division.records.map(row => row.outcome), [
    'ready', 'ready', 'ready', 'inexact_division', 'inexact_division', 'target_rejected', 'ready',
  ]);
  assert.deepEqual(division.records.map(row => row.details), [
    { offset_s: -3 }, { offset_s: 0 }, { offset_s: 3 }, 'offset_s', 'offset_s',
    [{ field: 'offset_s', reason: 'value_outside_domain' }], { offset_s: 1 },
  ]);
  for (const divisor of [0, -1, 1.5, 1000001, '1000']) {
    assert.match(check({ ...divided, migration: {
      ...divided.migration, divide: { offsetMilliseconds: divisor },
    } }, 2), /divide factor must be an integer/);
  }
  assert.match(check({ ...divided, migration: {
    ...divided.migration, scale: { offsetMilliseconds: 2 },
  } }, 2), /cannot scale and divide/);
  assert.match(check({ ...divided, target: { fields: {} }, migration: {
    drop: ['offsetMilliseconds'], divide: { offsetMilliseconds: 1000 },
  } }, 2), /cannot drop and divide/);
  const diagnosticDivision = check({ ...divided, report: 'diagnostics' }, 1);
  assert.equal(diagnosticDivision.records[0].details, null);
  assert.equal(diagnosticDivision.records[3].details, 'offset_s');
  const nullableRecipe = fixture('rehearse-nullable');
  const nullableReport = file('rehearse-nullable', 1);
  assert.deepEqual([nullableReport.passed, nullableReport.total], [3, 5]);
  assert.deepEqual(nullableReport.records.map(row => [row.outcome, row.details]), [
    ['ready', { cache_ttl_s: null }],
    ['ready', { cache_ttl_s: 30 }],
    ['ready', { cache_ttl_s: 15 }],
    ['inexact_division', 'cache_ttl_s'],
    ['target_rejected', [{ field: 'cache_ttl_s', reason: 'value_outside_domain' }]],
  ]);
  const requiredNullable = nullableRecipe.target;
  const requiredValue = { fields: { cache_ttl_s: { type: 'int', required: true, min: 0, max: 60 } } };
  const openOld = { fields: {}, open: true };
  const openNew = { fields: requiredNullable.fields, open: true };
  const compareRecords = (source, target, expected = 0) =>
    check({ mode: 'compare', source, target }, expected);
  const validateRecord = (contract, record, expected = 0) =>
    check({ mode: 'validate', contract, record }, expected);
  assert.equal(compareRecords(requiredValue, requiredNullable).compatible, true);
  const narrowing = compareRecords(requiredNullable, requiredValue, 1).findings;
  assert.deepEqual(narrowing, [{
    field: 'cache_ttl_s', reason: 'narrowed_domain', witness: { cache_ttl_s: null },
  }]);
  const unrestricted = compareRecords(openOld, openNew, 1).findings;
  assert.deepEqual(unrestricted.map(row => row.reason), ['new_required', 'previously_unrestricted']);
  assert.deepEqual(unrestricted[1].witness, { cache_ttl_s: [] });
  for (const [from, to, findings] of [
    [requiredNullable, requiredValue, narrowing],
    [openOld, openNew, unrestricted],
  ]) {
    for (const { witness } of findings) {
      assert.equal(validateRecord(from, witness).valid, true);
      assert.equal(validateRecord(to, witness, 1).valid, false);
    }
  }
  assert.deepEqual(validateRecord(requiredNullable, {}, 1).violations,
    [{ field: 'cache_ttl_s', reason: 'required' }]);
  assert.equal(validateRecord({ fields: {
    label: { type: 'string', allowed: ['online'], nullable: true },
    flag: { type: 'bool', nullable: true },
  } }, { label: null, flag: null }).valid, true);
  assert.match(validateRecord({ fields: { flag: { type: 'bool', nullable: 1 } } }, {}, 2),
    /nullable must be boolean/);
  const useNullDefault = {
    ...nullableRecipe, records: [{}], migration: {
      ...nullableRecipe.migration, defaults: { cache_ttl_s: null },
    },
  };
  assert.deepEqual(check(useNullDefault).records[0].details, { cache_ttl_s: null });
  assert.match(check({ ...useNullDefault, target: requiredValue }, 2), /default must match/);
  const replaceNullRecipe = fixture('rehearse-replace-null');
  const replacement = file('rehearse-replace-null', 1);
  assert.deepEqual([replacement.passed, replacement.total], [4, 6]);
  assert.deepEqual(replacement.records.map(row => [row.outcome, row.details]), [
    ['ready', { retry_delay_s: 10 }],
    ['ready', { retry_delay_s: 15 }],
    ['ready', { retry_delay_s: 30 }],
    ['ready', { retry_delay_s: 0 }],
    ['inexact_division', 'retry_delay_s'],
    ['target_rejected', [{ field: 'retry_delay_s', reason: 'value_outside_domain' }]],
  ]);
  const { replace_null: nullRule, defaults: missingRule, ...valueRules } = replaceNullRecipe.migration;
  const withoutReplacement = check({ ...replaceNullRecipe, migration: {
    ...valueRules, defaults: missingRule,
  } }, 1);
  assert.equal(withoutReplacement.records[0].outcome, 'target_rejected');
  assert.deepEqual(withoutReplacement.records.slice(1), replacement.records.slice(1));
  const withoutDefault = check({ ...replaceNullRecipe, migration: {
    ...valueRules, replace_null: nullRule,
  } }, 1);
  assert.equal(withoutDefault.records[1].outcome, 'target_rejected');
  assert.deepEqual(withoutDefault.records[1].details, [{ field: 'retry_delay_s', reason: 'required' }]);
  const rejectsNull = { fields: { retryDelayMs: { type: 'int' } } };
  assert.equal(check({ ...replaceNullRecipe, source: rejectsNull }, 1).records[0].outcome,
    'source_rejected');
  const nullableTarget = { fields: { retry_delay_s: {
    ...replaceNullRecipe.target.fields.retry_delay_s, nullable: true,
  } } };
  for (const invalid of [{ retry_delay_s: null }, { retry_delay_s: 61 }, { retry_delay_s: '10' }, { typo: 10 }]) {
    assert.match(check({ ...replaceNullRecipe, target: nullableTarget, migration: {
      ...replaceNullRecipe.migration, replace_null: invalid,
    } }, 2), /replace_null must give a non-null value matching its target field/);
  }
  const presentFalse = { fields: { enabled: { type: 'bool', nullable: true } } };
  const boolReport = check({ mode: 'rehearse', source: presentFalse, target: presentFalse,
    migration: { replace_null: { enabled: false } }, records: [{ enabled: null }, { enabled: true }, {}] });
  assert.deepEqual(boolReport.records.map(r => r.details), [{ enabled: false }, { enabled: true }, {}]);
  const routeRecipe = fixture('rehearse-null-choice');
  const routing = file('rehearse-null-choice', 1);
  assert.deepEqual([routing.passed, routing.total], [5, 6]);
  assert.deepEqual(routing.records.map(row => [row.outcome, row.details]), [
    ['ready', { delivery_route: null }],
    ['ready', { delivery_route: 'mail' }],
    ['ready', { delivery_route: 'page' }],
    ['ready', { delivery_route: 'mail' }],
    ['ready', { delivery_route: 'page' }],
    ['target_rejected', [{ field: 'delivery_route', reason: 'value_outside_domain' }]],
  ]);
  const currentRoute = routeRecipe.target.fields.delivery_route;
  for (const targetField of [
    { ...currentRoute, nullable: false },
    { type: 'bool', nullable: true },
    { type: 'int', nullable: true },
  ]) {
    assert.match(check({
      ...routeRecipe, target: { fields: { delivery_route: targetField } },
      migration: { rename: routeRecipe.migration.rename, remap: { route: { inherit: null } } },
    }, 2), /remap value must be a valid target choice/);
  }
  const noNullMapping = check({
    ...routeRecipe, migration: { ...routeRecipe.migration, remap: { route: { email: 'mail' } } },
  }, 1);
  assert.equal(noNullMapping.records[0].outcome, 'target_rejected');
  assert.deepEqual(noNullMapping.records.slice(1), routing.records.slice(1));
  const unrestrictedRoute = { fields: { delivery_route: { type: 'string', nullable: true } } };
  assert.deepEqual(
    check({ ...routeRecipe, target: unrestrictedRoute, records: [{ route: 'inherit' }] }).records[0].details,
    { delivery_route: null },
  );
  const reused = fixture('rehearse-reused-field-name');
  const reusedReport = file('rehearse-reused-field-name', 1);
  assert.deepEqual([reusedReport.passed, reusedReport.total], [2, 5]);
  assert.deepEqual(reusedReport.records.map(row => [row.outcome, row.details]), [
    ['ready', { service_name: 'api' }],
    ['ready', { service_name: 'worker' }],
    ['target_rejected', [{ field: 'service_name', reason: 'required' }]],
    ['target_rejected', [{ field: 'service_name', reason: 'required' }]],
    ['source_rejected', [{ field: 'service_name', reason: 'value_outside_domain' }]],
  ]);
  const collision = check({ ...reused, migration: { rename: reused.migration.rename } }, 1);
  assert.equal(collision.records[0].outcome, 'rename_collision');
  assert.match(check({ ...reused, migration: { drop: ['service_name'] } }, 2),
    /drop must name a retired source field/);
  const alsoRenamed = {
    ...reused,
    target: { fields: { ...reused.target.fields, previous_name: { type: 'string' } } },
    migration: { ...reused.migration, rename: { service: 'service_name', service_name: 'previous_name' } },
  };
  assert.match(check(alsoRenamed, 2), /cannot drop and rename the same field/);
  assert.deepEqual(check({ ...reused,
    migration: { ...reused.migration, defaults: { service_name: 'fallback' } },
    records: [{ service_name: 'stale' }],
  }).records[0].details, { service_name: 'fallback' });
  const openDrop = fixture('rehearse-open-drop');
  const normalized = file('rehearse-open-drop', 1);
  assert.deepEqual([normalized.passed, normalized.total], [3, 5]);
  assert.deepEqual(normalized.records.map(row => [row.outcome, row.details]), [
    ['ready', { service_id: 'api' }],
    ['ready', { service_id: 'worker' }],
    ['ready', { service_id: 'cache' }],
    ['target_rejected', [{ field: 'owner', reason: 'unknown_field' }]],
    ['source_rejected', [{ field: 'id', reason: 'value_outside_domain' }]],
  ]);
  assert.match(check({ ...openDrop, source: { ...openDrop.source, open: false } }, 2),
    /drop must name a retired source field/);
  const retained = { fields: { ...openDrop.target.fields, legacyTrace: { type: 'bool' } } };
  assert.match(check({ ...openDrop, target: retained }, 2), /drop must name a retired source field/);
  const passthrough = check({
    ...openDrop,
    target: { ...openDrop.target, open: true },
    records: [openDrop.records[3]],
  });
  assert.deepEqual(passthrough.records[0].details, { service_id: 'queue', owner: 'platform' });
  const diagnosticDrop = check({ ...openDrop, report: 'diagnostics' }, 1);
  assert.equal(diagnosticDrop.records[0].details, null);
  assert.deepEqual(diagnosticDrop.records[3].details, normalized.records[3].details);
  const openRename = fixture('rehearse-open-rename');
  const promoted = file('rehearse-open-rename', 1);
  const outside = [{ field: 'region', reason: 'value_outside_domain' }];
  assert.deepEqual([promoted.passed, promoted.total], [2, 6]);
  assert.deepEqual(promoted.records.map(row => [row.outcome, row.details]), [
    ['ready', { id: 'api', region: 'cn' }],
    ['ready', { id: 'jobs', region: 'edge' }],
    ['target_rejected', outside],
    ['rename_collision', 'region'],
    ['source_rejected', [{ field: 'id', reason: 'value_outside_domain' }]],
    ['target_rejected', outside],
  ]);
  const invalidRename = /rename must link distinct fields allowed by the source and declared by the target/;
  assert.match(check({ ...openRename, source: { ...openRename.source, open: false } }, 2), invalidRename);
  assert.match(check({ ...openRename, migration: { rename: { datacenter: 'unknown' } } }, 2), invalidRename);
  assert.match(check({ ...openRename, migration: { rename: { datacenter: 'datacenter' } } }, 2), invalidRename);
  assert.match(check({ ...openRename, migration: { rename: { datacenter: 'region', site: 'region' } } }, 2),
    /duplicate rename destination/);
  assert.match(check({ ...openRename, migration: { ...openRename.migration, drop: ['datacenter'] } }, 2),
    /cannot drop and rename the same field/);
  assert.match(check({ ...openRename, migration: { ...openRename.migration, remap: { datacenter: { cn: 'edge' } } } }, 2),
    /remap must name a retained or renamed source field/);
  const dualWrite = fixture('rehearse-dual-write');
  const reconciled = file('rehearse-dual-write', 1);
  assert.deepEqual([reconciled.passed, reconciled.total], [3, 6]);
  assert.deepEqual(reconciled.records.map(row => [row.outcome, row.details]), [
    ['ready', { timeout_s: 15 }],
    ['ready', { timeout_s: 30 }],
    ['rename_collision', 'timeout_s'],
    ['ready', { timeout_s: 25 }],
    ['inexact_division', 'timeout_s'],
    ['rename_collision', 'timeout_s'],
  ]);
  const strictMigration = { ...dualWrite.migration };
  delete strictMigration.merge_equal_renames;
  const strictDualWrite = check({ ...dualWrite, migration: strictMigration }, 1);
  assert.equal(strictDualWrite.passed, 2);
  assert.equal(strictDualWrite.records[1].outcome, 'rename_collision');
  assert.deepEqual(check({ ...dualWrite, migration: {
    ...strictMigration, merge_equal_renames: false,
  } }, 1), strictDualWrite);
  assert.match(check({ ...dualWrite, migration: {
    ...strictMigration, merge_equal_renames: 'true',
  } }, 2), /merge_equal_renames must be boolean/);
  const targetFirst = {
    mode: 'rehearse',
    source: { open: true, fields: { zl: { type: 'string', allowed: ['old'] } } },
    target: { fields: { a: { type: 'string', allowed: ['new'] } } },
    migration: { rename: { zl: 'a' }, remap: { zl: { old: 'new' } }, merge_equal_renames: true },
    records: [{ a: 'new', zl: 'old' }],
  };
  assert.deepEqual(check(targetFirst).records[0].details, { a: 'new' });
  const wrongType = check({ ...dualWrite, records: [{ timeoutMillis: 30000, timeout_s: '30' }] }, 1);
  assert.equal(wrongType.records[0].outcome, 'rename_collision');
  const aliases = fixture('rehearse-legacy-aliases');
  const aliased = file('rehearse-legacy-aliases', 1);
  assert.deepEqual([aliased.passed, aliased.total], [5, 8]);
  assert.deepEqual(aliased.records.map(row => [row.outcome, row.details]), [
    ['ready', { ttlSeconds: 45 }],
    ['ready', { ttlSeconds: 60 }],
    ['ready', { ttlSeconds: 25 }],
    ['rename_collision', 'ttlSeconds'],
    ['inexact_division', 'ttlSeconds'],
    ['ready', { ttlSeconds: 120 }],
    ['ready', { ttlSeconds: 30 }],
    ['rename_collision', 'ttlSeconds'],
  ]);
  const disabledAliases = { ...aliases.migration };
  delete disabledAliases.merge_equal_renames;
  assert.match(check({ ...aliases, migration: disabledAliases }, 2), /duplicate rename destination/);
  assert.match(check({ ...aliases, migration: {
    ...aliases.migration, merge_equal_renames: false,
  } }, 2), /duplicate rename destination/);
  const conflictingThird = check({ ...aliases, records: [{
    ttlSeconds: 25, ttl_s: 26, ttl_ms: 25000,
  }] }, 1);
  assert.equal(conflictingThird.records[0].outcome, 'rename_collision');
  const reversed = check({ ...aliases, migration: {
    ...aliases.migration, rename: { ttl_s: 'ttlSeconds', ttl_ms: 'ttlSeconds' },
  } }, 1);
  assert.deepEqual(reversed, aliased);
  const validationOnly = fixture('rehearse-validation-only');
  const checkedOnly = file('rehearse-validation-only', 1);
  assert.deepEqual([checkedOnly.passed, checkedOnly.total], [1, 5]);
  assert.deepEqual(checkedOnly.records.map(row => [row.outcome, row.details]), [
    ['ready', null],
    ['target_rejected', [{ field: 'id', reason: 'value_outside_domain' }]],
    ['target_rejected', [{ field: 'legacy', reason: 'unknown_field' }]],
    ['source_rejected', [{ field: 'id', reason: 'value_outside_domain' }]],
    ['source_rejected', [{ field: 'id', reason: 'required' }]],
  ]);
  const normalPreview = check({ ...validationOnly, report: 'full' }, 1);
  assert.deepEqual(normalPreview.records[0].details, { id: 2 });
  assert.deepEqual(normalPreview.records.slice(1), checkedOnly.records.slice(1));
  const activeRules = check({
    ...validationOnly, migration: { drop: ['legacy'] }, records: [validationOnly.records[2]],
  });
  assert.deepEqual(activeRules.records[0], { index: 0, outcome: 'ready', details: null });
  const sparseDiagnostics = fixture('rehearse-sparse-diagnostics');
  const sparseReport = file('rehearse-sparse-diagnostics', 1);
  assert.deepEqual([sparseReport.passed, sparseReport.total], [6, 9]);
  assert.deepEqual(sparseReport.records.map(row => row.outcome), [
    'ready', 'ready', 'ready', 'ready', 'ready', 'ready',
    'inexact_division', 'target_rejected', 'source_rejected',
  ]);
  const sparseFull = check({ ...sparseDiagnostics, report: 'full' }, 1);
  assert.deepEqual(sparseFull.records.slice(0, 6).map(row => row.details), [
    { ttlSeconds: 30, region: 'eu' }, { ttlSeconds: 30, region: 'us' },
    { ttlSeconds: 30, region: 'eu' }, { ttlSeconds: 30, region: 'us' },
    { ttlSeconds: 30, region: 'eu', tier: 'edge' }, { ttlSeconds: 30, region: 'eu' },
  ]);
  assert.deepEqual(sparseReport, {
    ...sparseFull,
    records: sparseFull.records.map(row => row.outcome === 'ready' ? { ...row, details: null } : row),
  });
  const extras = Object.fromEntries(
    Array.from({ length: 24 }, (_, i) => ['extra' + i, { keep: [i] }]),
  );
  const wideDiagnostics = {
    ...sparseDiagnostics,
    records: sparseDiagnostics.records.map(record => ({ ...record, ...extras })),
  };
  assert.deepEqual(check(wideDiagnostics, 1), sparseReport);
  const widePreview = check({ ...wideDiagnostics, report: 'full' }, 1);
  assert.deepEqual(widePreview.records[0].details, { ...extras, ttlSeconds: 30, region: 'eu' });
  assert.deepEqual(widePreview.records[1].details, { ...extras, ttlSeconds: 30, region: 'us' });
  assert.deepEqual(widePreview.records[3].details, { ...extras, ttlSeconds: 30, region: 'us' });
  assert.deepEqual(widePreview.records[4].details, { ...extras, ttlSeconds: 30, region: 'eu', tier: 'edge' });
  assert.deepEqual(widePreview.records[5].details, { ...extras, ttlSeconds: 30, region: 'eu' });
  assert.deepEqual(widePreview.records.slice(6), sparseFull.records.slice(6));
  const renameExtra = check({
    ...sparseDiagnostics, migration: { rename: { legacy_region: 'region' } },
    records: [{ ...extras, ttlSeconds: 30, legacy_region: 'eu' }],
  });
  assert.deepEqual(renameExtra.records[0], { index: 0, outcome: 'ready', details: null });
  const renameCollision = check({
    ...sparseDiagnostics, migration: { rename: { legacy_region: 'region' } },
    records: [{ ...extras, ttlSeconds: 30, legacy_region: 'eu', region: 'us' }],
  }, 1);
  assert.deepEqual(renameCollision.records[0], { index: 0, outcome: 'rename_collision', details: 'region' });
  const wideCollisionPreview = check({
    ...sparseDiagnostics, report: 'full', migration: { rename: { legacy_region: 'region' } },
    records: [{ ...extras, ttlSeconds: 30, legacy_region: 'eu', region: 'us' }],
  }, 1);
  assert.deepEqual(wideCollisionPreview, renameCollision);
  const sparseRules = {
    mode: 'rehearse',
    source: { fields: {}, open: true },
    target: { fields: { region: { type: 'string' }, status: { type: 'string' }, zone: { type: 'string' } } },
    migration: {
      rename: { old_region: 'region', region: 'status' },
      drop: Array.from({ length: 16 }, (_, i) => 'retired_' + i),
      defaults: { zone: 'default' },
      replace_null: { zone: 'replacement' },
    },
    records: [
      { region: 'active', zone: 'eu' },
      { old_region: 'east', region: 'active', zone: 'eu' },
      { zone: null }, {},
      { retired_15: true, zone: 'eu' },
      { region: 'active', status: 'existing', zone: 'eu' },
    ],
  };
  const sparseRulesPreview = check(sparseRules, 1);
  assert.deepEqual(sparseRulesPreview.records.map(row => [row.outcome, row.details]), [
    ['ready', { status: 'active', zone: 'eu' }],
    ['ready', { region: 'east', status: 'active', zone: 'eu' }],
    ['ready', { zone: 'replacement' }],
    ['ready', { zone: 'default' }],
    ['ready', { zone: 'eu' }],
    ['rename_collision', 'status'],
  ]);
  assert.deepEqual(check({ ...sparseRules, report: 'diagnostics' }, 1), {
    ...sparseRulesPreview,
    records: sparseRulesPreview.records.map(row => row.outcome === 'ready' ? { ...row, details: null } : row),
  });
  const scaledInPlace = check({
    mode: 'rehearse', report: 'diagnostics',
    source: { fields: { ttlSeconds: { type: 'int' } } },
    target: { fields: { ttlSeconds: { type: 'int', min: 7, max: 7 } } },
    migration: { divide: { ttlSeconds: 1000 } }, records: [{ ttlSeconds: 7000 }],
  });
  assert.equal(scaledInPlace.ready, true);
  const optionalFields = Object.fromEntries(
    Array.from({ length: 60 }, (_, i) => ['optional_' + i, { type: 'int' }]),
  );
  const wideFields = {
    ...optionalFields,
    accepted_null: { type: 'string', required: true, nullable: true },
    needed: { type: 'int', required: true },
    optional_flag: { type: 'bool' },
    port: { type: 'int', min: 1, max: 9 },
  };
  const sparseBad = { zz_extra: 0, port: 99, optional_flag: 'bad', accepted_null: null, aa_extra: 1 };
  const sparseErrors = [
    { field: 'port', reason: 'value_outside_domain' },
    { field: 'needed', reason: 'required' },
    { field: 'optional_flag', reason: 'value_outside_domain' },
    { field: 'aa_extra', reason: 'unknown_field' },
    { field: 'zz_extra', reason: 'unknown_field' },
  ];
  const wideContract = { fields: wideFields };
  const checkWide = (contract, record, status) => check({ mode: 'validate', contract, record }, status);
  assert.deepEqual(checkWide(wideContract, sparseBad, 1).violations, sparseErrors);
  const ordinaryRecord = { ...Object.fromEntries(Object.keys(optionalFields).map(key => [key, 0])), ...sparseBad };
  assert.deepEqual(checkWide(wideContract, ordinaryRecord, 1).violations, sparseErrors);
  assert.deepEqual(checkWide({ ...wideContract, open: true }, sparseBad, 1).violations, sparseErrors.slice(0, 3));
  assert.equal(checkWide(wideContract, { needed: 3, accepted_null: null }, 0).valid, true);
  return {
    fixtureFiles: 21, replayedWitnesses: breaking.findings.length + narrowing.length + unrestricted.length,
    openRecordFindings: open.findings.length,
  };
}

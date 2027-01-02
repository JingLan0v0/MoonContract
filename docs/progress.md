# MoonContract 0.1.84

Published on 2027-01-02. Locate sparse input fields by lower bound when validating fully required records.
See [acceptance evidence](acceptance.md).

# MoonContract 0.1.83

Published on 2027-01-02. Check projected target fields before copying sparse multiplication-only migration previews.
See [acceptance evidence](acceptance.md).

# MoonContract 0.1.82

Published on 2026-12-30. Reuse a private missing-field template when validating sparse records against fully required schemas.
See [acceptance evidence](acceptance.md).

# MoonContract 0.1.81

Published on 2026-12-28. Streamline partial record validation and batch migration while keeping preview data independent.
See [acceptance evidence](acceptance.md).

# MoonContract 0.1.80

Published on 2026-12-26. Normalize descending field declarations in linear time while retaining diagnostic order.
See [acceptance evidence](acceptance.md).

# MoonContract 0.1.79

Published on 2026-12-26. Visit sparse open records directly while preserving sorted validation diagnostics.
See [acceptance evidence](acceptance.md).

# MoonContract 0.1.78

Published on 2026-12-26. Visit closed record fields directly while preserving the order of diagnostics.
See [acceptance evidence](acceptance.md).

# MoonContract 0.1.77

Published on 2026-12-26. Reverse strictly descending enum declarations after validating the full sequence.
See [acceptance evidence](acceptance.md).

# MoonContract 0.1.76

Published on 2026-12-26. Short-circuit reflexive comparisons, validate ordered required fields in one pass and reuse missing-field diagnostics with independent result arrays.
See [acceptance evidence](acceptance.md).

# MoonContract 0.1.75

Published on 2026-12-26. Skip redundant comparisons for matching prefixes of sorted text enumerations.
See [acceptance evidence](acceptance.md).

# MoonContract 0.1.74

Published on 2026-12-26. Avoid excess witness template capacity for closed contracts with only required fields.
See [acceptance evidence](acceptance.md).

# MoonContract 0.1.73

Published on 2026-12-25. Tune sorted enum comparison for medium-sized subsets and add regression coverage for invalid field types.
See [acceptance evidence](acceptance.md).

# MoonContract 0.1.72

Published on 2026-12-24. Precompute rewrite membership for full closed records in batch rehearsals.
See [acceptance evidence](acceptance.md).

# MoonContract 0.1.71

Published on 2026-12-22. Restore the original first-key dispatch for shuffled records and guard the single-pass ordered fast path locally, addressing the shuffled-record performance regression in 0.1.70.
See [acceptance evidence](acceptance.md).

# MoonContract 0.1.70

Published on 2026-12-22. Streamline ordered record validation with compatible fallback behavior.
See [acceptance evidence](acceptance.md).

# MoonContract 0.1.69

Published on 2026-12-20. Reuse sorted source field names across wide open-to-closed rehearsal batches, keeping values and previews independent.
See [acceptance evidence](acceptance.md).

# MoonContract 0.1.68

Published on 2026-12-20. Return ordered required-field violations directly for empty records and remove two wrapper allocations per private enumeration index.
See [acceptance evidence](acceptance.md).

# MoonContract 0.1.67

Published on 2026-12-19. MoonContract streamlines validation of ordered records and empty contracts, parses simple type declarations directly, reuses migration field indexes and copies scalar arrays into independent previews.
See [acceptance evidence](acceptance.md).

# MoonContract 0.1.66

Published on 2026-12-19. MoonContract handles short enums and sparse required records more efficiently, reuses a private witness template and reduces work in ordered previews and remap validation. Returned witnesses and nested previews remain independent.
See [acceptance evidence](acceptance.md).

# MoonContract 0.1.65

Published on 2026-12-19. Validate only migration-touched or strengthened target fields after successful source validation, preserving fallback checks, diagnostics, and detached previews.
See [acceptance evidence](acceptance.md).

# MoonContract 0.1.64

Published on 2026-12-19. Copy ordered records and patch sparse migration fields while preserving diagnostics and detached previews.
See [acceptance evidence](acceptance.md).

# MoonContract 0.1.63

Published on 2026-12-18. MoonContract comparison and migration paths reuse cached counts and direct sorted access. Three independent local JS Release pairs observed lower time for full contract and enum comparison with identical reports; names64 was not claimed faster.
See [acceptance evidence](acceptance.md).

# MoonContract 0.1.62

Published on 2026-12-16. Contract parsing and migration preparation avoid repeated lookups while preserving ownership of prepared null replacement maps. The independent mutable-input probe matched the preceding release. Three paired local JS Release comparisons of the identical-contract fixture completed faster with identical reports. Rename preparation timing varied, so no rename-path speedup is claimed.
See [acceptance evidence](acceptance.md).

# MoonContract 0.1.61

Published on 2026-12-15. This release reduces repeated work in contract parsing and migration preparation, and retains binary membership checks when widening a smaller enum. The selected 1-to-32 enum comparison and ordinary enum fixture both ran faster than 0.1.60 in three paired local JS Release comparisons. The compared requests produced identical reports.
See [acceptance evidence](acceptance.md).

# MoonContract 0.1.60

Published on 2026-12-15. Remap preparation checks text domains directly and copies appropriately sized choice maps while retaining independent ownership. On the local 64-field JS Release fixture four alternating process pairs found about 16% lower paired median prepare-plus-run time, with identical reports. Repeated execution of an already prepared plan stayed within A/A variation.
See [acceptance evidence](acceptance.md).

# MoonContract 0.1.59

Published on 2026-12-14. Enum validation searches the canonical values and builds a member index on demand after 64 lookups. Local JS Release medians over five alternating groups moved from 0.1633 to 0.1062 ms for the wide enum comparison fixture. Repeated validation on an already parsed contract with 32 common-prefix members stayed within A/A variation after warmup. These are fixture-specific measurements.
See [acceptance evidence](acceptance.md).

# MoonContract 0.1.58

Published on 2026-12-12. Copy an unchanged map directly when its keys are in preview order and it passes the capacity guard. Nested previews still detach from inputs. In local release JS trials of 115 rehearsals of 192 ordered records, medians changed from 62.52 to 44.86 ms at 24 fields and from 78.37 to 46.83 ms at 40 fields. Shuffled, changing-key and mixed-width controls varied by +0.20% to +1.59%. No general speedup is claimed.
See [acceptance evidence](acceptance.md).

# MoonContract 0.1.57

Published on 2026-12-11. Single-value string enums compare against their private sorted value after checking the input string type. Multi-value enums retain map membership. Enum parsing, snapshots, nullability, case-sensitive Unicode matching and violation ordering remain unchanged. The recorded singleton-enum validation batch median changed from about 85.14255 to 58.86425 ms; the multi-value control was about 1.10% slower within its observed spread. No general or CLI speedup is claimed.
See [acceptance evidence](acceptance.md).

# MoonContract 0.1.56

Published on 2026-12-10. Sparse open-schema validation checks required and declared fields and returns sorted violations without allocating or sorting an unused unknown-field array. Closed-schema unknown-field handling and violation ordering remain unchanged. Six paired process medians changed from about 26.958 to 26.011 ms per 200-record x 512-call batch (about 3.5% less time); the dense closed control remained within noise. Only process medians were retained, not the nine within-process batch values. No general or CLI speedup is claimed.
See [acceptance evidence](acceptance.md).

# MoonContract 0.1.55

Published on 2026-12-10. Matching batch-local name-cache entries return the cached sorted names after checking the full original key order, without allocating a redundant key array. Cache construction still copies the raw order before sorting; disabled and short-record paths retain their original allocation and sorting behavior. Values are read from the current record, and key changes disable reuse for that batch. The retained three-run core execute benchmark changed from about 3.684 to 3.472 ms; the rotating-key control changed from about 8.053 to 8.410 ms, while a separate five-run median-only record reversed that control direction. No general or CLI speedup is claimed.
See [acceptance evidence](acceptance.md).

# MoonContract 0.1.54

Published on 2026-12-09. Empty preview arrays and objects now receive fresh independent containers before path construction and task insertion. Nonempty traversal, cycle checkpoints, sparse-map protection and ownership remain unchanged. Same-record and cross-record mutation regressions preserve input and sibling isolation. On the recorded 256-record batch with 16 empty-array placeholders per record, the five-run core median changed from 0.654602 to 0.574088 ms (about 12.3% less time). The nonempty control remained within noise; no general or CLI speedup is claimed.
See [acceptance evidence](acceptance.md).

# MoonContract 0.1.53

Published on 2026-12-09. Complete rehearsal previews copy compact small objects using Map.copy when capacity/4 is no greater than the current length, instead of forcing every object with fewer than 16 fields through reinsertion. Large sparse maps retain per-entry construction. Cycle checkpoints, shared-DAG ownership, diagnostics and dropped values retain their behavior. Benefits apply to the recorded core inputs and do not imply a CLI speedup.
See [acceptance evidence](acceptance.md).

# MoonContract 0.1.52

Published on 2026-12-09. Complete rehearsal previews reject cyclic in-memory JSON with ContractError instead of copying until host memory exhaustion. Immutable per-task doubling checkpoints detect repeated containers on an active path without quadratic ancestor scans or arbitrary depth limits. Finite shared DAG occurrences remain independent, sparse maps are rebuilt by current length, diagnostics skip copies and dropped cyclic values remain untouched. Regression tests cover 35 cycle-length/prefix combinations. Safety checks have measured overhead: the recorded 64-level finite-chain core control is about 15.7% slower and the wide control about 8.3% slower than the unguarded baseline; ordinary nested and sparse controls did not show a slowdown. No general performance gain is claimed.
See [acceptance evidence](acceptance.md).

# MoonContract 0.1.51

Published on 2026-12-08. Full previews of open-schema batches with at least eight records reuse a batch-local sorted key sequence for matching wide records. The cache is created lazily, stores only immutable names and is permanently disabled for that batch after the first key/order mismatch. Short, diagnostic and closed-schema paths retain their prior behavior. The representative 256-record batch performs one source-name sort instead of 256; all 256 successful differential variants matched. Preview ownership and repeated-run data freshness are preserved. Measurements apply only to the recorded inputs and do not establish universal CLI gains.
See [acceptance evidence](acceptance.md).

# MoonContract 0.1.50

Published on 2026-12-08. Removed 26 ordinary explanatory comments while preserving implementation tokens, API documentation and semantic markers. Only necessary version metadata changed.
See [acceptance evidence](acceptance.md).

# MoonContract 0.1.49

Published on 2026-12-08. Wide complete records reuse matching ordered entries during validation and continue with key lookup after the first mismatch. All 736 local baseline comparisons matched 0.1.47, including 384 cases checked against independent expected violations.
See [acceptance evidence](acceptance.md).

# MoonContract 0.1.48

Published on 2026-12-08. Wide complete records reuse matching ordered entries during validation and continue with key lookup after the first mismatch. All 736 local baseline comparisons matched 0.1.47, including 384 cases checked against independent expected violations.
See [acceptance evidence](acceptance.md).

# MoonContract 0.1.47

Published on 2026-12-07. Larger validated remap tables reserve their known field and option counts. All 165 local baseline comparisons matched 0.1.46, and prepared remaps retained their own validated data after caller edits.
See [acceptance evidence](acceptance.md).

# 本地候选 0.1.47

2026-12-07 完成本地测量、回归和离线包预检。代码提交为 3fa1e0a9a1f6f73a37ba33cb2b4789b69958a5b9。见 [本轮验证记录](local-optimization-2026-12-07.md)。远端上一发布版本为 0.1.46。

# MoonContract 0.1.46

Published on 2026-12-07. Contract comparison reuses fields at matching sorted positions and reserves the required witness fields in one allocation. All 30 aligned-schema report comparisons and witness replays matched 0.1.45.
See [acceptance evidence](acceptance.md).

# MoonContract 0.1.45

Published on 2026-12-07. Wide nested objects with compact tables reuse their key structure in complete rehearsal previews. Nested arrays and objects are still detached from the input, and the original order, exact numeric spellings and diagnostics are retained.
See [acceptance evidence](acceptance.md).

# MoonContract 0.1.44

Published on 2026-12-06. Wide, complete closed records already in preview order can be copied without rebuilding their maps. The Release comparison used 256 parsed records with 64 fields. Ordered previews were 2.144 to 1.858 ms and ordered long-key previews were 9.533 to 4.770 ms. Reverse-order and last-two-swapped controls were 2.941 to 2.984 and 2.085 to 2.311 ms. Small and nested open controls were 0.262 to 0.279 and 3.072 to 3.120 ms. Changed previews and diagnostics were 3.339 to 3.417 and 0.933 to 0.912 ms. Measurements used already parsed records and prepared plans, with 30 warmups and 21 alternating batches of 16 runs. All 18 reports matched 0.1.43, including mixed-length Unicode keys.
See [acceptance evidence](acceptance.md) for the tested source and install.

# MoonContract 0.1.43

Published on 2026-12-06. Enum declarations now detect repeated choices while walking the sorted options and reserve lookup space from the parsed field and option counts. The local Release comparison compiled schemas from already parsed JSON. The median for 64 fields with 32 choices each was 545.33 to 413.49 microseconds. The 64-field mixed and boolean controls were 43.33 to 39.93 and 30.68 to 28.50 microseconds. The two-field and small enum controls were 0.96 to 0.93 and 1.07 to 0.96 microseconds. Each used 1,000 warmups and 21 alternating batches of 500 compilations. All 37 CLI outputs matched 0.1.42, including 22 invalid schemas. A narrowed-enum witness was checked against both schemas.
See [acceptance evidence](acceptance.md) for the tested source and install.

# MoonContract 0.1.42

Published on 2026-12-06. The prepared rehearsal retains the target checks that still matter for records accepted by the source when no migration rule changes the row. Changed rows and closed targets that might reject old keys use the full validation. The local Release comparison used 256 records with 64 fields and two tightened declarations. Median full preview was 2.632 to 1.979 ms and diagnostics was 1.493 to 0.870 ms. Open-target diagnostics was 1.425 to 0.807 ms, sparse diagnostics 0.255 to 0.173 ms, and the changed-record preview control was 3.100 to 3.111 ms. With plan preparation included, the wide full preview was 2.701 to 2.029 ms and the two-field control was 3.162 to 3.544 microseconds. Each used 40 warmups and 25 interleaved batches. All 44 reports matched 0.1.41, including 12 generated schema pairs tested in both output modes.
See [acceptance evidence](acceptance.md) for the tested source and install.

# MoonContract 0.1.41

Published on 2026-12-06. The local Release comparison reused prepared rules and parsed data. The main case had 256 records with 64 declared fields and updated values in place. The migration map reserves capacity from the actual projected key count and skips conflict lookups for plans without renames. The in-place full preview median was 5.858 to 4.199 ms and the diagnostic median was 5.794 to 4.210 ms. The unchanged, rename-heavy, sparse and 48-drop controls were 3.772 to 3.032, 8.306 to 6.520, 0.910 to 0.712 and 2.621 to 2.133 ms respectively. Each case used 40 warmups and 25 alternating batches of 20 runs. All sixteen reports matched 0.1.40, including ordered errors and open-target projection.
See [acceptance evidence](acceptance.md) for the tested source and install.

# MoonContract 0.1.40

Published on 2026-12-06. The Release comparison reused prepared plans and parsed data for 256 records. Closed-source records held 64 declared fields, and the open-source nested case added a 96-key object with a small nested array. Full unchanged preview median was 2.959 to 2.860 ms, full flat migration median was 3.557 to 3.563 ms, and full preview with wide nested objects was 10.209 to 9.533 ms. The small nested control was 7.660 to 7.797 ms and the diagnostic control was 3.342 to 3.437 ms. Each used 40 warmups and 25 interleaved batches of 20 runs. All fourteen reports matched 0.1.39.
See [acceptance evidence](acceptance.md) for the tested source and install.

# MoonContract 0.1.39

Published on 2026-12-06. Local Release measurements reused prepared plans and parsed records. The 256-record case used 64 fields, including 32 renamed fields, mixed booleans, integers and strings, and integer and string conversions. The full preview median was 4.858 to 4.403 ms and diagnostics 5.092 to 4.629 ms. The eight-field diagnostic control was 0.887 to 0.859 ms. Each comparison used 40 warmups and 25 interleaved batches of 20 runs. All eight reports matched 0.1.38, including explicit, mapped and defaulted null values, conflicts, inexact division, and source and target rejections.
See [acceptance evidence](acceptance.md) for the tested source and install.

# MoonContract 0.1.38

Published on 2026-12-06. A local Release comparison used prepared rules and parsed records for a batch of 256 closed records. The source and open target each declared 64 fields, with eight relevant source inputs. Diagnostic median was 3.883 to 1.552 ms for complete records and 8.852 to 1.727 ms for records missing two optional fields. The full preview control was 4.219 to 4.307 ms. Each comparison used 30 warmups and 21 interleaved batches of 14 runs. All 12 reports matched 0.1.37, including collisions, inexact division, missing fields, invalid domains, default values and present open-source extra fields.
See [acceptance evidence](acceptance.md) for the tested source and install.

# MoonContract 0.1.37

Published on 2026-12-06. With prepared rules and parsed records, a local Release comparison used 256 closed records of 64 fields. The changing full preview median was 7.444 to 3.844 ms, the full preview with no rules was 6.952 to 3.404 ms, and closed-target diagnostics were 8.101 to 3.931 ms. Open-target projected diagnostics were 1.080 to 1.099 ms. Comparisons used 30 warmups and 21 interleaved batches of 14 runs. All 11 CLI reports matched 0.1.36, including Unicode field order, partial records, same-size open records with extras, closed record rejection, and the first collision.
See [acceptance evidence](acceptance.md) for the tested source and install.

# MoonContract 0.1.36

Published on 2026-12-06. A local Release comparison reused parsed records and prepared plans for a batch of 256 records with 32 integer unit conversions per record. Full preview median changed from 2.688 to 2.665 ms and diagnostics from 2.700 to 2.663 ms. Each comparison used 30 warmups and 21 interleaved batches of 14 runs. Full and diagnostic reports matched 0.1.35 byte for byte, including negative values, negative zero, null pass-through and replacement, missing fields, inexact division, target range violations and rejected source spellings.
See [acceptance evidence](acceptance.md) for the tested source and install.

# MoonContract 0.1.35

Published on 2026-12-06. A local Release comparison measured contract compilation from already parsed JSON. Median time for 64 mixed fields was 51.602 to 45.569 microseconds, for 64 boolean fields it was 35.608 to 32.345, and the two-field control was 1.217 to 0.982. Each comparison used 1,000 warmups and 21 interleaved batches of 500 operations. All 20 CLI cases matched 0.1.34 byte for byte, including 14 malformed contracts that checked diagnostic precedence.
See [acceptance evidence](acceptance.md) for the tested source and install.

# MoonContract 0.1.34

Published on 2026-12-06. A local Release comparison used an already parsed 64-integer-field contract and parsed records. Median validation for out-of-range records was 3.010 to 1.966 microseconds, and for valid records it was 2.378 to 2.818. Each comparison used 3,000 warmups and 21 interleaved batches of 2,000 operations. In five independent repeats with version order alternated, the median of valid-record medians was 2.583 to 2.385 microseconds, and the out-of-range median was 2.859 to 2.000 microseconds. All 37 CLI cases matched 0.1.33, including range endpoints, negative zero, fractional and exponent spellings, rounded and underflowing numbers, and migration factors.
See [acceptance evidence](acceptance.md) for the tested source and install.

# MoonContract 0.1.33

Published on 2026-12-06. A local Release comparison used 64 declared fields, eight of them required, and parsed records. Median time with one extra key was 4.624 to 3.198 microseconds, with 16 it was 8.807 to 7.550, and with 128 it was 25.387 to 25.169. The valid closed control was 2.472 to 2.115 and the open control was 2.449 to 2.079. Each comparison used 3,000 warmups and 21 interleaved batches of 2,000 operations. All 14 CLI reports were byte-identical to 0.1.32, with diagnostic order independently checked.
See [acceptance evidence](acceptance.md) for the tested source and install.

# MoonContract 0.1.32

Published on 2026-12-06. With already parsed records and contracts, local Release median validation time for 64 boolean fields was 3.789 to 3.486 microseconds against 0.1.31. The sparse eight-field result was 0.643 to 0.639 microseconds. Each measurement used 3,500 warmups and 23 interleaved batches of 3,000 validations. Output streams, exit codes, nullable and absent-field semantics, and migration option handling matched in 52 CLI cases.
See [acceptance evidence](acceptance.md) for the tested source and install.

# MoonContract 0.1.31

Published on 2026-12-06. In a local Release comparison of 256 records with 384 scalar samples each, median full-preview time changed from 2.333 to 1.423 ms. The timed operation reused parsed input and prepared rules, after 24 warmups and across 21 interleaved batches of 16 runs. Full previews, diagnostics and rejected reports were byte-identical to 0.1.30, including all 256 preserved decimal spellings.
See [acceptance evidence](acceptance.md) for the tested source and install.

# MoonContract 0.1.30

Published on 2026-12-06. For two parsed 64-field contracts in a local Release comparison against 0.1.29, the retained-field median was 3.19 to 1.89 microseconds and the one-narrowing median was 4.29 to 2.34 microseconds. Each comparison was measured after 3,000 warmups and across 21 interleaved batches of 1,500 operations, excluding parsing, serialization, and startup. Nine CLI reports matched byte for byte. Seven source-valid, target-invalid witnesses were replayed independently.
See [acceptance evidence](acceptance.md) for the tested source and install.

# MoonContract 0.1.29

Published on 2026-12-06. For a local Release comparison of two already parsed 64-field contracts, including 48 integers, median time changed from 5.52 to 4.49 microseconds per comparison after 3,000 warmups and 21 interleaved batches of 1,500 comparisons. This excludes parsing, serialization, and Node startup. The output matched 0.1.28 byte for byte for 144 ordered domain pairs in both directions, and 238 counterexamples were independently checked against both domains.
See [acceptance evidence](acceptance.md) for the tested source and install.

# MoonContract 0.1.28

Published on 2026-12-06. In a local Release comparison with 0.1.27 on 256 sparse records (224 unchanged) and 65 presence-triggered rules, median prepared-batch time was 0.576 to 0.165 ms for diagnostics and 0.628 to 0.221 ms for full previews. Each measurement used 30 warmups and 21 interleaved batches of 15 runs. It excluded plan preparation, input parsing, serialization, and Node startup. Both successful reports and rejected rows matched byte for byte.
See [acceptance evidence](acceptance.md) for the tested source and install.

# MoonContract 0.1.27

Published on 2026-12-06. For a local full preview of 256 records all requiring a unit conversion and carrying 96 scalar extras plus a nested extra, Release execution median fell from 14.22 ms to 11.19 ms across 15 interleaved batches of eight runs. JSON parsing, serialization and Node startup were excluded. Full previews, successful diagnostics and rejected reports matched 0.1.26 byte for byte.
See [acceptance evidence](acceptance.md) for the tested source and install.

# MoonContract 0.1.26

Published on 2026-12-06. On a local full preview batch of 256 wide records, with 16 needing migration, Release execution median fell from 14.13 ms to 10.31 ms across 15 interleaved batches of eight runs, excluding JSON parsing, serialization and Node startup. Full previews and both successful and failing diagnostics were byte-identical to 0.1.25.
See [acceptance evidence](acceptance.md) for the tested source and install.

# MoonContract 0.1.25

Published on 2026-12-06. In a local comparison of two prepared contracts with 64 enum fields, each expanding from two options to 32, comparison median fell from 0.047 ms to 0.017 ms. The timer measured only the comparison after contracts were prepared. Sixteen CLI comparison fixtures were byte-identical to 0.1.24, and the generated witnesses were revalidated against both contracts.
See [acceptance evidence](acceptance.md) for the tested source and install.

# MoonContract 0.1.24

Published on 2026-12-06. For a batch of 256 records with three present fields against a 64-field contract, local Release execution median fell from 1.21 ms to 0.29 ms across 15 interleaved batches of eight runs, excluding JSON parsing, serialization and Node startup. Full previews, successful diagnostics and ordered rejection reports for open and closed contracts matched 0.1.23 byte for byte.
See [acceptance evidence](acceptance.md) for the tested source and install.

# MoonContract 0.1.23

Published on 2026-12-06. The full migration preview now reuses its owned top-level record map and copies nested objects and arrays only as needed for ownership. For a local batch of 256 migrated records with 96 scalar extras and one nested extra each, Release execution median fell from 17.00 ms to 15.77 ms across 15 interleaved batches of eight runs. Measurement excluded JSON parsing, serialization, and Node startup. Complete previews and diagnostic reports matched 0.1.22 byte for byte.
See [acceptance evidence](acceptance.md) for the tested source and install.

# MoonContract 0.1.22

Published on 2026-12-06. Twenty-one CLI fixtures and the wide-record regressions passed. In a diagnostic batch of 256 records with 96 additional fields each, all requiring a migration, Release execution median fell from 12.94 ms to 0.40 ms. The timing used 15 interleaved batches of eight runs and excluded Node startup and JSON parsing. Successful and rejected diagnostics and complete preview output remained byte-identical to 0.1.21.
See [acceptance evidence](acceptance.md) for the tested source and install.

# MoonContract 0.1.21

Published on 2026-12-06. Twenty-one CLI fixtures passed. In a local mixed-format diagnostic batch of 256 records with 96 extra fields each and 16 required migrations, Release execution median fell from 12.51 ms to 0.94 ms. Measurement excluded Node startup and JSON parsing and used 15 interleaved batches of eight runs per version. Diagnostic success and failure reports and complete preview output matched version 0.1.20 byte for byte.
See [acceptance evidence](acceptance.md) for the tested source and install.

# MoonContract 0.1.20

Published on 2026-12-06. Twenty CLI fixtures passed. On 256 records with 96 extra fields each and an empty migration recipe, the local Release execution median fell from 12.29 ms to 0.10 ms. This measurement excluded JSON parsing and Node startup and used 15 interleaved batches of eight runs each. Successful diagnostic reports, rejected diagnostic reports and complete preview output all matched 0.1.19 byte for byte.
See [acceptance evidence](acceptance.md) for the tested source and install.

# MoonContract 0.1.19

Published on 2026-12-06. Nineteen CLI fixtures passed. The published 0.1.18 CLI rejected a recipe with several legacy names for a single target field. The same explicit merge recipe in 0.1.19 migrated five of eight records, including alternatives expressed in different units. Conflicting values, inexact division and values outside the target contract were all blocked. Strict mode still rejected a duplicate rename destination.
See [acceptance evidence](acceptance.md) for the tested source and install.

# MoonContract 0.1.18

Published on 2026-12-06. Eighteen CLI fixtures passed. In the dual-write example, the existing rules on 0.1.17 migrated two of six records. With explicit equal-value merging in 0.1.18, three migrated. The extra success had two valid values that matched after converting milliseconds to seconds. Conflicting, invalid and inexact values were still blocked. The opted-in rehearsal diagnosed an inexact division explicitly.
See [acceptance evidence](acceptance.md) for the tested source and install.

# MoonContract 0.1.17

Published on 2026-12-06. The isolated regression failed on 0.1.16 when editing a successful rehearsal report mutated the original JSON input and linked previews. In 0.1.17 successful full previews own their nested objects and arrays. Mutating one preview leaves the original input and another preview independent. The CLI report remained byte-identical for a nested JSON input, including the original number spelling.
See [acceptance evidence](acceptance.md) for the tested source and install.

# MoonContract 0.1.16

Published on 2026-12-06. Seventeen CLI fixtures passed. Version 0.1.15 rejected a rename from an unmodeled field in an open source contract. Version 0.1.16 rehearsed the same six records, migrated two, and reported a colliding target name, invalid source data and target type or enum violations.
See [acceptance evidence](acceptance.md) for the tested source and install.

# MoonContract 0.1.15

Published on 2026-12-06. Sixteen CLI fixtures passed. Version 0.1.14 rejected retiring an undeclared field when the source contract was open. With the same manifest, 0.1.15 retired only the named field and migrated three of five records. An unrelated extra field and an invalid source ID remained visible as violations.
See [acceptance evidence](acceptance.md) for the tested source and install.

# MoonContract 0.1.14

Published on 2026-12-06. Fifteen CLI fixtures passed. Version 0.1.13 rejected the explicit retirement rule for a reused name. The same manifest in 0.1.14 migrated two of five records, using the canonical source value. The missing canonical field remained a target error and invalid legacy data remained a source error.
See [acceptance evidence](acceptance.md) for the tested source and install.

# MoonContract 0.1.13

Published on 2026-12-06. Fourteen CLI fixtures passed. The same nullable string migration was rejected as invalid by 0.1.12. In 0.1.13, five of six records were ready. A retired string choice mapped to an explicit null, existing null values still used their configured replacement, and an unmapped retired choice remained a target violation.
See [acceptance evidence](acceptance.md) for the verified source, package and install.

# MoonContract 0.1.12

Published on 2026-12-06. Thirteen CLI fixtures passed. The same six records were rehearsed with the old rules on 0.1.11 and with explicit null replacement on 0.1.12. The new rule raised readiness from three to four records. The null value was replaced after rename in target units. Missing values still used the independent default. Exact numeric conversions, zero, nonzero remainders and target violations kept their existing outcomes.
See [acceptance evidence](acceptance.md) for the verified source, package and install.

# MoonContract 0.1.11

Published on 2026-12-06. Twelve CLI fixtures passed. The same nullable migration manifest was rejected as invalid by 0.1.10. In 0.1.11, three of five records were ready. Explicit null survived rename, a present integer was converted, and an absent field received the default. The other records had a nonzero remainder or violated the target range. Replaying the compatibility findings confirmed that removing nullability breaks existing null-valued records.
See [acceptance evidence](acceptance.md) for the verified source, package and install.

# MoonContract 0.1.10

Published on 2026-12-06. Eleven CLI fixtures passed. Reverse unit conversion accepted exact signed quotients and zero, rejected positive and negative remainders, and kept target-range validation and target-unit defaults. The upgrade fixture returned four ready records out of seven. The tests also rejected invalid divisors, conflicting conversions and dropped inputs.
See [acceptance evidence](acceptance.md) for the verified source, package and install.

# MoonContract 0.1.9

Published on 2026-12-06. A prepared rehearsal matched the one-shot report and retained validated defaults after edits to the original rule document. Ten CLI fixtures and seven unit checks per build mode passed. In a local benchmark of 1,200 batches of 8 records with 32 fields, the seven-run median was 480.7 ms per one-shot workload and 282.6 ms with plan reuse.
See [acceptance evidence](acceptance.md) for the verified source, package and install.

# MoonContract 0.1.8

Published on 2026-12-06. Ten CLI fixtures passed. The unit migration converted signed integers exactly, applied default values in the new unit and rejected target-range failures. Four of five example records were ready. The tests also checked an exact 1,000,000 result, a larger product, invalid factors and conflicting rules.
See [acceptance evidence](acceptance.md) for the verified source, package and install.

# MoonContract 0.1.7

Published on 2026-12-06. Nine CLI fixtures passed. The choice migration renamed the field and applied each mapping once. Three of four records were ready, and the unmatched legacy choice received a target rejection. Invalid choices and contradictory rules were rejected.
See [acceptance evidence](acceptance.md) for the verified source, package and install.

# MoonContract 0.1.6

Published on 2026-12-05. Eight CLI fixtures passed. The diagnostics example kept the verdict, record indexes and failure reasons while omitting successful migrated values. Explicit full output matched the default and invalid modes returned exit 2.
See [acceptance evidence](acceptance.md) for the verified source, package and install.

# MoonContract 0.1.5

Published on 2026-12-05. The retired-field fixture accepted both records after applying the explicit drop rule. Without the rule, the target rejected the record retaining the legacy field. Both build modes also rejected duplicate, unknown, still-declared and conflicting drop rules. All seven CLI fixtures passed.
See [acceptance evidence](acceptance.md) for the verified source, package and install.

# MoonContract 0.1.4

Published on 2026-12-05. The migration rehearsal examples covered 2/2 ready records and a blocked batch with 1/4 ready. They exercised non-overwriting defaults, field renames, destination collisions, source and target rejection. The explicit migration was applied to supplied records in memory.
See [acceptance evidence](acceptance.md) for the verified source, package and install.

# MoonContract 0.1.3

Published on 2026-12-05. All 4 CLI fixtures produced identical output. Local medians for 18,000 validations against 64 fields with 32 enum values each were 266.4 ms before and 234.6 ms after, across seven runs each.
See [acceptance evidence](acceptance.md) for the verified source, package and install.

# MoonContract 0.1.2

Published on 2026-12-05. All 4 CLI fixtures produced identical output. Local medians for 400 comparisons each generating 64 standalone witnesses were 254.9 ms before and 175.3 ms after, across seven runs each.
See [acceptance evidence](acceptance.md) for the verified source, package and install.

# MoonContract 0.1.1

Published on 2026-12-05. The four CLI fixtures produced identical output. Local medians for 900 comparisons of two 64-field contracts with 32 enum values per field were 237.9 ms before and 136.7 ms after, across seven runs each.
See [acceptance evidence](acceptance.md) for the verified source, package and install.

# MoonContract 0.1.0

The first local MVP was verified on 2026-12-04. See the README for the build
and example commands, and [acceptance evidence](acceptance.md) for the
verified source commit and exact checks.

The [GitHub repository](https://github.com/JingLan0v0/MoonContract) is public. The first version was published as
[`JingLan0v0/contract@0.1.0`](https://mooncakes.io/docs/JingLan0v0/contract@0.1.0) on 2026-12-05. A clean anonymous exact-version install passed in
Debug and Release.

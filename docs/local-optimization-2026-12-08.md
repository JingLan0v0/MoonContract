# Local optimization verification: MoonContract 0.1.48

> This file records the local stage before upload. The subsequent publication is recorded in [acceptance evidence](acceptance.md).

Date: 2026-12-08. This section records local checks before publication. Online publication is tracked separately in acceptance.md.

Wide, complete records reuse their entries while their iteration order matches the sorted contract. At the first mismatch, remaining declarations use the original keyed lookup. Small and initially reversed inputs retain the original loop. Required-field, unknown-field and value diagnostics keep their previous ordering.

Baseline: `694e82de839942e7d938fbc2cb83aa99e2cea1e8`.
Code commit: `77b6ec0d4fd92b987e15f8382cc34992cc1d22c7`.

Exact baseline comparisons: 736; independent expected-output checks: 384.
Debug and Release verification, CLI scenarios, format/check, API signature comparison and clean extraction verification passed. Unit totals per mode: 20.

## Release benchmark

Node.js v24.14.0; Intel(R) Core(TM) i9-14900HX. Parsed/prepared inputs, startup and parsing excluded. 1,000 warmups; 31 alternating batches. Milliseconds per operation. These are local results for the listed workloads.

| Workload | Batch size | Baseline ms | Candidate ms | Change |
| --- | ---: | ---: | ---: | ---: |
| ordered-64-short | 2000 | 0.002707100 | 0.001606600 | -40.65% |
| ordered-64-long | 2000 | 0.015121100 | 0.003873100 | -74.39% |
| reverse-64-long | 2000 | 0.015422950 | 0.015467800 | +0.29% |
| late-swap-64-long | 2000 | 0.015304400 | 0.004371600 | -71.44% |
| ordered-64-errors | 2000 | 0.002419550 | 0.001583750 | -34.54% |
| small-2 | 2000 | 0.000069200 | 0.000076000 | +9.83% |

Raw samples, exact inputs with SHA-256, artifact hashes and runnable benchmark/regression drivers are retained in the workspace round `优化验证-20261208-101521`. Reproduce from that directory with `node measure.mjs MoonContract` and `node regression.mjs MoonContract`; the baseline and candidate release CLIs must be built first.

The small-record control measured roughly 7 ns more per validation; this is not a universal speedup claim. Reversed records were essentially unchanged. The earlier String.compare experiment was rejected after its long-string workload slowed down; none of that implementation is retained.

## Package preflight

The code archive contains 50 files; SHA-256 `710d8c3eb180644f23c1cd537627ce9232b9590e03a2445159ba6253b17096cb`. Every file matched its Git code commit after newline normalization. The archive was preserved outside the checkout before adding this record. Later documentation commits produce a different release archive hash.

The configured DeepSeek helper was unavailable. No helper suggestions or tests are claimed for this round.

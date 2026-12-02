# Regression, release, and continuous evaluation demo

**15 minutes after Gaby’s slides.** Use the saved results from the synthetic Hosted Agent lab. The decision is **HOLD v11**; show the recovery plan with v10 as the known-good version. This walkthrough does not change traffic or enable recurring runs.

## 1. Compare — 4 minutes

**Say:** “Last week we scored the agent. Today we use those results to decide whether to expose users to a change. We compare the same cases by ID before looking at averages.”

**Show:** v10 and v11 in Foundry. They use the same container image and model deployment. The deliberate behavior change is `JSONPLACEHOLDER_BASE_URL`: v11 points to an invalid REST endpoint. The release label also differs.

From the repo root, compare the two saved live deterministic runs:

```powershell
.\evaluation\scripts\Compare-ReleaseResults.ps1 `
  -BaselineCsv .\evaluation-results\v10\20261123-120631\results.csv `
  -CandidateCsv .\evaluation-results\v11-v2\20261123-132250\results.csv
```

The CSVs are local, gitignored run artifacts from the *Evaluate Agent Quality* workshop. If they are unavailable, show the recorded results below. Exit code `1` is the expected gate result for this candidate. The script checks IDs, tiers, queries, and scored coverage; before using other CSVs, confirm the dataset version, check definitions, agent versions, and run conditions from the run records. The CSVs alone do not prove those inputs were held fixed.

| Paired outcome | Cases |
|---|---:|
| Passed on both | 10 |
| Passed on v10, failed on v11 — regressions | 10 |
| Failed on v10, passed on v11 — improvements | 0 |
| Failed on both | 0 |
| Missing or unscored | 0 |

**Drill into `smoke-002`:** v11 called `get_user_posts` but returned `rest_unavailable` instead of posts. In Excel, filter the candidate CSV on `Verdict = FAIL` and show `ToolSelectionPass` and `ForbiddenText`. The 20-case comparison covers smoke, regression, and challenge. It is a lab result, not an estimate of production quality.

## 2. Gate — 4 minutes

**Say:** “Both versions chose the right tools on every case. Only the baseline returned the expected outcomes across the suite. A good tool-selection score doesn’t offset missing results.”

These are **workshop example rules applied retrospectively**, not NFCU policy. For a real release, agree on the rules before evaluating the candidate.

| Gate | Workshop example rule | v10 | v11 | Candidate result |
|---|---|---:|---:|---|
| Required evidence | Score all 20 required cases on both versions | 20/20 | 20/20 | PASS |
| Tool selection | 100% on required cases | 100% | 100% | PASS |
| Regression | No new failures in this suite | 20/20 pass | 10/20 pass | **BLOCK: 10 new failures** |

**Optional Foundry cross-check:** open `smoke run 202611231751` (v10) and `smoke run 202611231657` (v11). Both scored 5/5 on Intent Resolution. These are separate five-question judge runs, not inputs to the deterministic gate. Use the `smoke-002` trace to inspect the failed tool, or use the saved CSV if the portal is slow. The text-only judge did not see structured tool calls, so inspect its rationale against the trace before treating a disputed score as an agent defect.

### Release decision record

| Record | Entry |
|---|---|
| Release identity | Hosted Agent baseline v10; candidate v11; invalid REST base URL in candidate |
| Comparison | Dataset v2 smoke, regression, and challenge; deterministic tool selection and answer-text checks; 20 matched IDs |
| Evidence | Local CSVs above, with each run’s `summary.md` recording its routed version; Foundry smoke run names above for supplemental review |
| Disposition | **HOLD v11. No canary, promotion, or waiver.** Independent holdout was not run and is reserved for final validation. |
| Ownership | Service owner fixes the endpoint; evaluation owner reruns the paired suite; authorized release owner records any future approval. No approval is implied by this record. |
| Recovery target | v10, verified after the evaluation fault run by the Hosted Agent smoke test |

## 3. Release and recover — 3 minutes

**Show:** the [dependency-failure runbook](../docs/runbooks/dependency-failures.md) and `hosted-agent/scripts/Rollback-HostedAgent.ps1`.

**Say:** “The next candidate restores the REST endpoint. We rerun baseline and candidate under the same checks, review holdout independently, and obtain approval before exposure. An eligible candidate can start with an internal cohort, then a small canary and broader rollout. We expand only after representative traffic gives us enough health and quality evidence.”

If the rollout degrades, the rollout owner halts expansion, restores the tested recovery target with approval, and verifies health **and** successful tool-backed tasks. A comparison script can stop CI/CD on a blocking result; the protected release stage owns approval and promotion.

## 4. Learn after release — 4 minutes

| Show | Explain |
|---|---|
| **Hosted Agent - operations** workbook and alert runbook | System health: failed requests, dependency errors, latency. On-call scopes the affected version and follows the runbook. |
| Foundry **Improve → Evaluations → Create**, scheduled evaluation with an existing dataset | Outcome quality: replay the same approved read-only smoke cases to look for drift. Show the setup screen; leave it unsubmitted. |
| Evaluation run details | Evaluation health: check attempted and scored counts, unscored cases, judge errors, and freshness. A configured rule alone is not evidence that scoring works. Hold further expansion when required quality evidence is missing. |
| [Dataset change log](datasets/CHANGELOG.md) | Learning loop: a confirmed REST failure became an explicit check for `rest_unavailable` in v2. Assign an owner to review the next failure, approve expected behavior, version the case, and rerun. |

**Close:** “The paired results tell us what got worse. The gate tells us whether to expose users. Today the answer is hold v11, fix the dependency, and bring back fresh evidence.”

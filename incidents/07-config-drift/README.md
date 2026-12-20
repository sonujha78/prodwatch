# Incident 07: Configuration Drift

## Scenario

Someone fixes something by hand on the server, for example removing or changing a container,
and the real infrastructure no longer matches the code. Nobody reviewed the change, it is not
recorded anywhere, and the next deployment may undo it or break because of it.

Here the Terraform-managed probe container (`prodwatch-blackbox`) is removed by hand.

## Reproduce

    ./incidents/07-config-drift/trigger.sh

The script runs a drift check (expecting none), removes the container by hand, runs the drift
check again (expecting drift), reconciles with Terraform and measures how long the probe takes
to report healthy again. Output is saved in `last-run.txt`.

## How detection works

`scripts/drift_check.sh` runs `terraform plan -detailed-exitcode`. Terraform refreshes its
state from the real infrastructure and compares it with the code: exit code 0 means no drift
and 2 means drift. Run it from a scheduler to catch drift early.

The synthetic probe also feeds `EdgeProbeFailed`, and `TargetDown` fires if the probe
container is missing for 2 minutes.

## Diagnosis and resolution

See `runbooks/config-drift.md`.

## Post-incident review

### Observed results (real run)

| Step | Result |
|---|---|
| Baseline drift check | No drift |
| Probe container removed by hand | Drift check reports `1 to add` |
| Terraform reconcile | Container recreated in 1 second |
| Fresh successful probe sample in Prometheus | 7 seconds after Terraform started (limited by the 15 s scrape interval) |
| Final drift check | No drift |

**Findings**

- The first version of this drill reported drift on a freshly applied setup. Docker silently adds
  a swap allowance of twice the memory limit when only `memory` is set, so the real container had
  `memory_swap = 64` while the code said nothing. Pinning `memory_swap = 32` removed the false
  alarm. A drift check that cries wolf gets ignored, so make defaults explicit in code.
- The first version also claimed recovery "in 2 seconds". It had read an old probe sample from
  before the container was removed. The script now waits for a sample newer than the start of
  the reconcile.

- **Prevention:** make every change through code review and the pipeline, run the drift check
  on a schedule and alert on drift, and limit who can change infrastructure directly.

# Configuration Drift

**Trigger:** `./scripts/drift_check.sh` exits with code 2, or something was changed by hand outside the code.

## Impact

The real infrastructure no longer matches the code. Changes made by hand are invisible to
reviewers, are lost when the resource is recreated, and make the next deployment unpredictable.

## Diagnosis

1. `./scripts/drift_check.sh` shows what differs (for example a resource deleted outside Terraform).
2. `./scripts/tf.sh plan` shows the full detail of what would change.
3. Ask who changed it and why. If the manual change was a needed fix, move it into the code first.

## Resolution

1. Reconcile the infrastructure with the code: `./scripts/tf.sh apply -auto-approve`.
2. Re-run `./scripts/drift_check.sh` and confirm it reports no drift.
3. If the manual change was correct, update the Terraform code and commit it, so it is not undone again.

## Prevention

- Make every change through code review and the pipeline, not by hand.
- Run the drift check on a schedule and alert when it finds a difference.
- Restrict who can change infrastructure directly.

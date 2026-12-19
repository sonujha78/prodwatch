# Restore from Backup

**Trigger:** data was deleted or corrupted (for example a DELETE without a WHERE clause, or a bad migration).

## Impact

Data is missing or wrong. Everything written after the last backup is lost when you restore.

## Steps

1. Stop making it worse: stop whatever caused the damage and tell the team.
2. List backups: `ls -lt backups/`. Pick the newest one from before the damage.
3. Test the backup first, without touching live data: `./scripts/restore.sh <file>`.
   It restores into a scratch database and prints how many orders it contains.
4. Restore for real: `./scripts/restore.sh <file> --live`. This stops the API and worker,
   replaces the data and starts them again. It asks for confirmation.
5. Confirm: `curl -s localhost:8080/ready` and `curl -s localhost:8080/orders`.
6. Re-queue orders that were still pending: `./scripts/requeue_pending.sh`.
7. Work out what was lost (everything between the backup time and the damage) and tell the owners.

## Prevention

- Take backups on a schedule (cron or a timer) and test restores regularly: an untested backup is not a backup.
- Keep copies off the machine.
- Use least privilege so routine access cannot run destructive statements, and review changes before running them.

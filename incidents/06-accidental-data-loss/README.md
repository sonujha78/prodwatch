# Incident 06: Accidental Data Deletion and Recovery from Backup

## Scenario

Someone runs `DELETE FROM orders` without a WHERE clause. Every order disappears and the API
returns an empty list. The only way back is the latest backup, and anything written after that
backup is lost.

This drill measures the two numbers that matter in a recovery:

- **RTO (recovery time objective):** how long recovery takes.
- **RPO (recovery point objective):** how much data is lost, meaning the orders created
  between the last backup and the accident.

## Reproduce

Warning: this deletes all orders in the `prodwatch` database and restores them from backup.

    ./incidents/06-accidental-data-loss/trigger.sh

The script takes a verified backup, creates 10 more orders, deletes every order, restores from
the backup and prints RTO and RPO. The output is saved in `last-run.txt`.

## How backup and restore work

- `scripts/backup.sh` runs `pg_dump`, compresses the result, verifies that it is a valid archive
  containing the orders data, and keeps the newest 7 backups. Backups are git-ignored.
- `scripts/restore.sh <file>` restores into a scratch database and reports the order count,
  which proves the backup is usable without touching live data.
- `scripts/restore.sh <file> --live` stops the API and worker, replaces the live data, starts
  them again and waits for the API to be ready. It asks for confirmation.

## Diagnosis

1. Users report missing data, or `GET /orders` returns an empty list.
2. The request rate looks normal and no alert fires, because nothing is technically down.
   Data loss is silent, which is why backups and tested restores matter.
3. Find out when it happened and pick the newest backup from before that moment.

## Resolution

See `runbooks/restore-from-backup.md`.

## Post-incident review

Real figures are in `last-run.txt`.

- **Prevention:** scheduled backups, regular restore tests, copies stored off the machine,
  least-privilege database access, and review of destructive statements before they run.

# Ansible

`site.yml` prepares the working environment and is idempotent: running it twice changes nothing
the second time. It runs from a small Docker image, so nothing is installed on the host.

    ./scripts/ansible.sh                   # apply
    ./scripts/ansible.sh --check --diff    # report drift without changing anything

What it does: checks RAM and free disk, creates `backups/`, creates `deploy/.env` from the example
if missing (never overwrites it) and keeps it private (`0600`), makes the scripts executable, and
generates a ready-to-install cron schedule for daily backups in `generated/` (git-ignored).

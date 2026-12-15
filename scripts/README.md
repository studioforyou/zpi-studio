# Scripts

- `db/create_dev_account.sql`: creates an active local account with chosen roles for an existing Firebase user. Usage: [Local development, section 4](https://github.com/studioforyou/zpi-studio/wiki/Local-development#4-konta-do-pracy) in the Wiki.
- `check_db_numbering.py`: checks the names and numbers of the backend's Flyway migrations and seeds. Backend CI runs it with `--base` set to the pull request's target branch, so a new migration or seed has to take the next free number there. Run it locally before opening a pull request: `python3 scripts/check_db_numbering.py --base origin/main` (after `git fetch`).

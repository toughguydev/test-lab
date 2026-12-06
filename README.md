# test-lab

Automated test jobs. Inputs and outputs are encrypted; nothing readable is stored here.

- `run.sh` — job steps
- `public.key` — public key for encrypting outputs (age)
- `.github/workflows/run.yml` — runs only on dispatch, never on pull requests

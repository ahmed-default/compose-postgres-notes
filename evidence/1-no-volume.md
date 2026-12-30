# Run 1: no volume, the note is gone

- workflow run: https://github.com/ahmed-default/compose-postgres-notes/actions/runs/52729941234
- commit: e088f22 (ci: prove on the runner that the note does not survive compose down/up)
- runner: ubuntu-latest, job `no-volume`, 18s
- compose file used: `docker-compose.yml` as it was first written, taken from commit 10810fe

What the job printed, copied from the run summary:

    no-volume
    rows before down/up: 1
    rows after down/up:  0
    app-side wait for postgres: db ready after 1544ms (attempts: 4)

The workflow fails the job unless `rows_before >= 1` and `rows_after == 0`, so a green
run means the note was accepted and then really disappeared.

# Run 2: with a named volume the note survives

- workflow run: https://github.com/ahmed-default/compose-postgres-notes/actions/runs/52763135892
- commit: d5ca7b5 (ci: a second job that fails if the note does not survive)
- runner: ubuntu-latest, 34s, two jobs in one run

Copied from the run summary.

## no-volume: docker-compose.yml as it was first written, from commit 10810fe

    POST /api/notes        -> {"id":1,"text":"this note should outlive a compose down and up","created_at":"2026-12-30T13:48:24.422Z"}
    rows before down/up    -> 1
    volumes after down     -> none
    rows after down/up     -> 0
    GET /api/notes after   -> []
    app-side wait          -> db ready after 1039ms (attempts: 3)

## with-volume: docker-compose.yml at this commit, pgdata on /var/lib/postgresql/data

    POST /api/notes        -> {"id":1,"text":"this note should outlive a compose down and up","created_at":"2026-12-30T13:48:18.753Z"}
    rows before down/up    -> 1
    volumes after down     -> with-volume_pgdata (local)
    rows after down/up     -> 1
    GET /api/notes after   -> [{"id":1,"text":"this note should outlive a compose down and up","created_at":"2026-12-30T13:48:18.753Z"}]
    app-side wait          -> db ready after 39ms (attempts: 1)

The with-volume job fails unless `rows_after` equals `rows_before`, so a green run
means the row really came back. Both app-side waits are from the second start, the
one after `docker compose down`: without a volume that start runs init.sql again on
an empty directory, with a volume the data directory is already there.

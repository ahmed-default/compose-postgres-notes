# compose-postgres-notes

A small Notes API on Postgres, run with `docker compose`, built to answer one question
with numbers instead of words: what does a named volume actually do?

Every number below was printed by `.github/workflows/compose-proof.yml` on GitHub
Actions (`ubuntu-latest`) and copied out of the run summary. The workflow takes the
first version of `docker-compose.yml` out of git history, runs the same sequence against
that file and against the current one, and fails the build when the note does not come
back.

## The result

| compose file | rows before `down` + `up` | rows after `down` + `up` |
| --- | ---: | ---: |
| first version, no volume for the data directory | 1 | **0** |
| current, `pgdata` named volume | 1 | **1** |

What the API returned after the round trip with the volume in place:

```json
[{"id":1,"text":"this note should outlive a compose down and up","created_at":"2026-12-30T18:24:42.434Z"}]
```

## Why the first version loses the note

`db/init.sql` is mounted into `/docker-entrypoint-initdb.d`, and the postgres image runs
those files once, only when the data directory is empty. Without a volume the data
directory lives in the container's own filesystem, so `docker compose down` throws it
away, the next `up` starts from an empty directory, and `init.sql` runs again: same
table, no rows. The second start in the no-volume job logged exactly that, a fresh
`db ready` and an empty table, every time.

The fix is three lines:

```yaml
    volumes:
      - pgdata:/var/lib/postgresql/data
...
volumes:
  pgdata:
```

`docker compose down` removes containers and networks. It does not remove named volumes
unless you ask with `-v`, and the workflow does not ask. That is the whole trick, and it
is why `docker compose down -v` is the command that still loses data.

## Healthchecks, depends_on, restart

With `depends_on: condition: service_healthy` and a healthcheck on both services:

| measurement | value |
| --- | ---: |
| app waited for postgres, no healthcheck, first start | 1547 ms, 4 attempts |
| app waited for postgres, `service_healthy` | 22 ms, 1 attempt |
| `docker compose up -d --wait` for the whole stack | 20.8 s, build included |
| app healthy again after its process was ended | 6 s |

`docker compose ps` after `up --wait`:

```
SERVICE                        STATUS
app                            Up 5 seconds (healthy)
db                             Up 11 seconds (healthy)
```

The waiting does not disappear when you add the healthcheck, it moves: the app container
is not created until postgres reports healthy, so its own retry loop does no work, and
compose is the thing that waits.

## A finding worth keeping: `docker kill` is not a crash

The restart test failed three times before it worked, and the reason is worth writing
down. `docker kill` on the app container left it `Exited (137)` with `Restarting: false`,
even though `docker inspect` reported `unless-stopped` and the container had been up for
18 seconds. Two plain alpine containers in the same job showed it is not about this
compose file:

```
NAMES                  STATUS
probe-unless-stopped   Up 22 seconds
probe-always           Exited (137) 10 seconds ago
```

`probe-always` was killed through the Docker API and stayed dead. `probe-unless-stopped`
had its process ended from inside the container (`docker exec ... kill -TERM 1`) and the
daemon restarted it. On this runner a container killed through the API counts as stopped
by hand, and no restart policy applies to it. The workflow therefore ends the app's
process from inside the container, which is what a crash looks like to the daemon.

## Running it yourself

```console
$ docker compose up -d --build
$ curl -s -X POST localhost:3000/api/notes -H 'content-type: application/json' -d '{"text":"hello"}'
$ curl -s localhost:3000/api/notes
$ docker compose down
$ docker compose up -d
$ curl -s localhost:3000/api/notes    # the note is still there
$ docker compose down -v              # now it is gone
```

The workflow runs the same thing headlessly, twice, and writes the numbers into the run
summary.

## What this does not prove

- No Docker daemon runs on the machine this was written on, so every number here comes
  from GitHub's runner and from nowhere else. The repository has no local measurements.
- The 20.8 s for `up --wait` includes building the image. The waiting on postgres alone
  is the 11 seconds postgres took to report healthy.
- `postgres:16-alpine` is pinned on purpose. The image's data directory is part of the
  contract this repository is about, so it should not change under the file.

## The app

Express and `pg`, no ORM: `GET /healthz` (also checks the database), and CRUD on
`/api/notes`. Five files, because the database is the subject here, not the app.

```
src/app.js       the express app factory, takes a pg pool
src/db.js        the pool, and the retry loop that logs how long it waited
src/server.js    the entrypoint, closes the server on SIGTERM
db/init.sql      the notes table, created once per empty data directory
Dockerfile       node:20-alpine, production dependencies only, runs as node
docker-compose.yml
scripts/compose-demo.sh        post a note, down, up, count the rows
.github/workflows/compose-proof.yml
evidence/                      the captured output of each run
```

## The captured runs

- [`evidence/1-no-volume.md`](evidence/1-no-volume.md): 1 row in, 0 rows out.
- [`evidence/2-with-volume.md`](evidence/2-with-volume.md): 1 row in, 1 row out.
- [`evidence/3-healthchecks.md`](evidence/3-healthchecks.md): the waits, the restart, and
  the `docker kill` finding.

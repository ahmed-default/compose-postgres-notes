# Run 3: healthchecks, depends_on and the restart policy

- workflow run: https://github.com/ahmed-default/compose-postgres-notes/actions/runs/52812439498
- commit: 1ac39ac (ci: end the app process from inside the container instead of killing it)
- runner: ubuntu-latest, run #14, all four jobs green

Copied from the run summary.

## What the healthchecks bought

    compose up --wait returned after 20846 ms
    SERVICE STATUS
    app Up 5 seconds (healthy)
    db Up 11 seconds (healthy)
    app-side wait: db ready after 22ms (attempts: 1)

Without a healthcheck the app has to wait for postgres itself: in the no-volume job of
the same run it waited 1547ms over 4 attempts. With `depends_on: condition:
service_healthy` the app container is only created once postgres is healthy, so its own
wait was 22ms and one attempt. The waiting did not disappear, it moved into compose,
which took 20.8s for the whole stack, build included.

## The restart test

    restart policy on the app container: unless-stopped
    app healthy again after its process was killed: yes (6s)
    compose-postgres-notes-app-1   Up 6 seconds (healthy)

    app log, with timestamps:
    app-1  | 2026-12-30T18:25:05.989006267Z db ready after 22ms (attempts: 1)
    app-1  | 2026-12-30T18:25:05.994173588Z notes api listening on :3000
    app-1  | 2026-12-30T18:25:24.047289105Z db ready after 20ms (attempts: 1)
    app-1  | 2026-12-30T18:25:24.050745494Z notes api listening on :3000

Two startups in that log, four seconds apart, is the whole restart.

## A finding worth keeping: docker kill is not a crash

The first three attempts killed the container with `docker kill`. It never came back,
even though `docker inspect` reported the policy as `unless-stopped` and the container
had been up for 18 seconds. A probe with two plain alpine containers showed why:

    NAMES                  STATUS
    probe-unless-stopped   Up 22 seconds
    probe-always           Exited (137) 10 seconds ago

`probe-always` was killed with `docker kill` and stayed dead. `probe-unless-stopped`
had its process ended from inside the container (`docker exec ... kill -TERM 1`) and the
daemon restarted it. So on this runner a container killed through the Docker API counts
as stopped by hand, and no restart policy applies to it. The restart test ends the app's
process from inside the container, which is what a crash looks like to the daemon.

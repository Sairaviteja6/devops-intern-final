# DevOps Intern Final Assessment — End-to-End NGINX Pipeline

[![CI](https://github.com/Sairaviteja6/devops-intern-final/actions/workflows/ci.yml/badge.svg)](https://github.com/Sairaviteja6/devops-intern-final/actions/workflows/ci.yml)

- **Candidate:** Malneedi Sai ravi teja
- **Submission Date:** 2026-12-30
- **Repository:** [https://github.com/Sairaviteja6/devops-intern-final](https://github.com/Sairaviteja6/devops-intern-final)
- **Container Registry:** `ghcr.io/sairaviteja6/devops-intern-final`
- **Vendored Reference Application:** [`kyopark2014/hello-nginx-kubernetes`](https://github.com/kyopark2014/hello-nginx-kubernetes) (static NGINX `index.html` + `Dockerfile`, with Kubernetes manifests replaced by a HashiCorp Nomad service specification)

---

## Architecture Overview

Every commit and pull request flows through a connected, reproducible pipeline where each stage consumes the output of the previous stage:

```text
+-------------------+     +------------------------------------------+     +----------------------------------+
|  Source Control   |     |         GitHub Actions CI (.yml)         |     |     GitHub Container Registry    |
|  GitHub (main /   | --> | 1. lint  : shellcheck + hadolint        | --> |  ghcr.io/sairaviteja6/           |
|  feature/* + PRs) |     | 2. build : docker build (BUILD_SHA)     |     |  devops-intern-final:<sha>,      |
+-------------------+     | 3. test  : run container + healthcheck.sh|     |  devops-intern-final:latest      |
                          | 4. publish (main): push to GHCR          |     +----------------------------------+
                          +------------------------------------------+                       |
                                                                                             v
+-------------------+     +------------------------------------------+     +----------------------------------+
|   Grafana Loki    |     |            Promtail Collector            |     |     HashiCorp Nomad + Consul     |
|  Loki :3100 +     | <-- | Scrapes Docker logs via docker.sock,     | <-- |  nginx-app.nomad.hcl (docker)    |
|  Grafana :3000    |     | attaches job, container, nomad_alloc_id, |     |  Dynamic port -> :8080,          |
|  (LogQL Explore)  |     | service, and stream labels             |     |  Consul HTTP /healthz (10s/2s)   |
+-------------------+     +------------------------------------------+     +----------------------------------+
```

---

## Prerequisites (Pinned Versions)

| Tool | Verified Version | Purpose |
| :--- | :--- | :--- |
| **Docker Engine** | `29.1.3` (`docker compose` `2.40.3`) | Build and run containers and monitoring stack |
| **HashiCorp Nomad** | `2.1.1` | Orchestrate the `nginx-app` service job |
| **HashiCorp Consul** | `2.1.1` | Service discovery and HTTP `/healthz` health checks |
| **ShellCheck** | `0.11.0` | Static analysis of shell scripts under `scripts/` |
| **Hadolint** | `2.19.0` | Lint `app/Dockerfile` against best practices |
| **curl** & **jq** | `8.18.0` / `1.8.1` | HTTP health checks and JSON API inspection |

---

## Quick Start

From a clean machine with the prerequisites above running (takes 6 commands from clone to running application, health check, and monitoring stack):

```bash
git clone https://github.com/Sairaviteja6/devops-intern-final.git && cd devops-intern-final
shellcheck scripts/sysinfo.sh scripts/healthcheck.sh && hadolint app/Dockerfile
docker build --build-arg BUILD_SHA="$(git rev-parse --short HEAD)" -t devops-intern-final:local ./app
docker run -d --name nginx-app -p 8080:8080 devops-intern-final:local
./scripts/healthcheck.sh http://localhost:8080/healthz
docker compose -f monitoring/docker-compose.yaml up -d
```

To verify the rendered page and response headers:

```bash
curl -isS http://localhost:8080/ | head -n 12
```

---

## Repository Layout

```text
devops-intern-final/
├── README.md
├── .gitignore
├── app/
│   ├── Dockerfile
│   ├── index.html
│   └── nginx.conf
├── scripts/
│   ├── sysinfo.sh
│   └── healthcheck.sh
├── .github/
│   └── workflows/
│       └── ci.yml
├── nomad/
│   └── nginx-app.nomad.hcl
├── monitoring/
│   ├── loki-config.yaml
│   ├── promtail-config.yaml
│   ├── docker-compose.yaml
│   └── loki_setup.md
└── docs/
    └── screenshots/
        └── grafana-explore-loki.png
```

---

## Task 1 — Source Control

- Initialised public repository [`Sairaviteja6/devops-intern-final`](https://github.com/Sairaviteja6/devops-intern-final) with `.gitignore` excluding `.idea/`, `.vscode/`, OS files, runtime logs, and local state directories.
- Vendored the starting NGINX `Dockerfile` and `index.html` from [`kyopark2014/hello-nginx-kubernetes`](https://github.com/kyopark2014/hello-nginx-kubernetes) on `main`, then built each task incrementally across feature branches (`feature/scripts-and-container`, `feature/nomad-and-monitoring`, `feature/docs-and-readme`) using Conventional Commits (`chore:`, `feat:`, `fix:`, `ci:`, `docs:`).
- Opened, self-reviewed (`COMMENT` review), and merged pull requests into `main` after green CI checks, and tagged the final release as `v1.0.0`.

Verify history, executable index mode, and tag:

```bash
git log --oneline --graph --decorate
```

---

## Task 2 — Linux Scripting

Implemented two POSIX-compatible scripts with `set -euo pipefail`, marked executable in Git (`100755`), and verified clean with ShellCheck `0.11.0`:
- [`scripts/sysinfo.sh`](scripts/sysinfo.sh) — prints user/UID, hostname, kernel release, ISO-8601 UTC timestamp, human-readable disk usage, memory usage, and Docker daemon status.
- [`scripts/healthcheck.sh`](scripts/healthcheck.sh) — accepts `$1` (defaulting to `http://localhost:8080`), asserts HTTP `200`, and exits `0` on success or `1` with diagnostics on failure.

### Commands and Observed Output

```bash
$ git ls-files --stage scripts/
100755 418dd3cdac4d1043cdd18d3b27602fa13228a32b 0	scripts/healthcheck.sh
100755 d51958e602e546ae875bbba59ee8bd08aac722df 0	scripts/sysinfo.sh

$ shellcheck scripts/sysinfo.sh scripts/healthcheck.sh
# (exits 0 with no errors or warnings)
```

Sample output of `./scripts/sysinfo.sh`:

```text
$ ./scripts/sysinfo.sh
=== Host System Information ===
User / UID      : root (UID: 0)
Hostname        : Malneedi
Kernel Release  : 6.18.33.2-microsoft-standard-WSL2
System Date     : 2026-12-30T17:24:14Z

=== Disk Usage ===
Filesystem      Size  Used Avail Use% Mounted on
none            3.8G     0  3.8G   0% /usr/lib/modules/6.18.33.2-microsoft-standard-WSL2
/dev/sde       1007G  2.5G  954G   1% /
C:\             476G  473G  3.4G 100% /mnt/c
tmpfs           3.8G     0  3.8G   0% /tmp

=== Memory Usage ===
               total        used        free      shared  buff/cache   available
Mem:           7.6Gi       688Mi       6.2Gi       3.5Mi       833Mi       6.9Gi
Swap:          2.0Gi          0B       2.0Gi

=== Docker Daemon Status ===
Docker daemon: active (Server version 29.1.3)
```

Sample output of `./scripts/healthcheck.sh` (success and failure paths):

```text
$ ./scripts/healthcheck.sh http://localhost:8080
OK: http://localhost:8080 returned HTTP 200.

$ ./scripts/healthcheck.sh http://localhost:8080/healthz
OK: http://localhost:8080/healthz returned HTTP 200.

$ ./scripts/healthcheck.sh http://localhost:8080/does-not-exist
FAIL: http://localhost:8080/does-not-exist returned HTTP 404 (expected 200).

$ ./scripts/healthcheck.sh http://localhost:19999
curl: (7) Failed to connect to localhost port 19999 after 0 ms: Could not connect to server
FAIL: Request to http://localhost:19999 failed (curl exit code 7).
```

---

## Task 3 — Containerisation

Hardened [`app/Dockerfile`](app/Dockerfile) and [`app/nginx.conf`](app/nginx.conf):
- Base image pinned to `nginx:1.27-alpine` (no `latest` base tag).
- Runs unprivileged as numeric `USER 101:101` (`nginx`), binding unprivileged port `8080` with temp paths and PID file under `/tmp`.
- Exposes `/healthz` returning `200 ok\n` (with `access_log off;` so health probes do not flood application logs) and declares `EXPOSE 8080` + `HEALTHCHECK` using built-in `wget`.
- Accepts `ARG BUILD_SHA=dev`, injecting it into both `app/index.html` and the `X-Build-SHA` response header.

### Commands and Observed Output

```bash
$ hadolint app/Dockerfile
# (exits 0 with no warnings)

$ docker build --build-arg BUILD_SHA="$(git rev-parse --short HEAD)" -t devops-intern-final:local ./app
...
Successfully built 8eb8d9f80ae2
Successfully tagged devops-intern-final:local

$ docker images devops-intern-final:local
IMAGE                       ID             DISK USAGE   CONTENT SIZE   EXTRA
devops-intern-final:local   8eb8d9f80ae2       48.3MB             0B

$ docker run -d --name nginx-test -p 8080:8080 devops-intern-final:local
$ docker exec nginx-test id
uid=101(nginx) gid=101(nginx) groups=101(nginx)

$ docker inspect --format '{{.State.Health.Status}}' nginx-test
healthy
```

Output of `curl` against `/` and `/healthz`:

```text
$ curl -isS http://localhost:8080/
HTTP/1.1 200 OK
Server: nginx
Date: Wed, 30 Dec 2026 17:37:08 GMT
Content-Type: text/html
Content-Length: 2388
Last-Modified: Wed, 30 Dec 2026 17:37:00 GMT
Connection: keep-alive
ETag: "6b35413c-954"
X-Build-SHA: 6e705ab
Accept-Ranges: bytes

<!DOCTYPE html>
<html lang="en">
...
    <dl>
      <dt>Candidate</dt>
      <dd>Malneedi Sai ravi teja</dd>
      <dt>Assessment Date</dt>
      <dd>2026-12-30</dd>
      <dt>Build Identifier</dt>
      <dd>6e705ab</dd>
    </dl>
...

$ curl -isS http://localhost:8080/healthz
HTTP/1.1 200 OK
Server: nginx
Date: Wed, 30 Dec 2026 17:37:08 GMT
Content-Type: text/plain
Content-Length: 3
Connection: keep-alive
X-Build-SHA: 6e705ab

ok
```

---

## Task 4 — Continuous Integration

[`.github/workflows/ci.yml`](.github/workflows/ci.yml) runs on `push` and `pull_request` to `main` with top-level `permissions: { contents: read }`:

1. `lint` — checks executable permissions on `scripts/*.sh`, runs `shellcheck`, and runs `hadolint/hadolint-action@v3.5.0` against `app/Dockerfile`.
2. `build` (`needs: lint`) — builds the image passing `BUILD_SHA=${{ github.sha }}`, verifies size is `< 60 MB`, and exports the tarball artifact (`actions/upload-artifact@v7`).
3. `test` (`needs: build`) — loads the exact artifact (`actions/download-artifact@v8`), runs the container on port `8080`, polls `/healthz`, runs `./scripts/healthcheck.sh` against `/` and `/healthz`, asserts non-root UID (`uid != 0`), and verifies `X-Build-SHA: ${{ github.sha }}`.
4. `publish` (`needs: test`, `push` to `main` only, `permissions: { contents: read, packages: write }`) — authenticates with `GITHUB_TOKEN` via `docker/login-action@v4` and pushes `ghcr.io/sairaviteja6/devops-intern-final:${{ github.sha }}` and `:latest` via `docker/build-push-action@v7` (`provenance: false`, `sbom: false`).

Observed `main` workflow run (`53170863216`):

```text
Lint scripts and Dockerfile  completed  success
Build container image        completed  success
Integration test container   completed  success
Publish image to GHCR        completed  success
```

---

## Task 5 — Orchestration with Nomad

[`nomad/nginx-app.nomad.hcl`](nomad/nginx-app.nomad.hcl) defines `job "nginx-app"` (`type = "service"`, group `"web"`, task `"nginx"`, `docker` driver):
- Parameterised `image_tag` HCL variable pulling `ghcr.io/sairaviteja6/devops-intern-final:${var.image_tag}`.
- Allocated `100` MHz CPU and `64` MB memory (matches the assessment spec with zero deviation; Alpine NGINX uses ~8–12 MB RSS under load).
- Dynamic port allocation mapping named port `http` to container port `8080`.
- Consul service registration (`provider = "consul"`) with HTTP `/healthz` check (`interval = "10s"`, `timeout = "2s"`).
- Rolling `update` stanza (`max_parallel = 1`, `min_healthy_time = "10s"`, `healthy_deadline = "2m"`, `auto_revert = true`), plus `restart` and exponential `reschedule` policies.

### Commands and Observed Output

Start Consul and Nomad dev agents:

```bash
consul agent -dev -bind=127.0.0.1 -client=127.0.0.1 &
nomad agent -dev -bind=127.0.0.1 -network-interface=lo -consul-address=127.0.0.1:8500 &
```

Validate, plan, run, and inspect the job deploying the GHCR image built in Task 4:

```text
$ nomad job validate nomad/nginx-app.nomad.hcl
Job validation successful

$ nomad job plan -var="image_tag=f6530cb59ac3e018ba3814f000f265a7c52f387c" nomad/nginx-app.nomad.hcl
+ Job: "nginx-app"
+ Task Group: "web" (1 create)
  + Task: "nginx" (forces create)

Scheduler dry-run:
- All tasks successfully allocated.

Job Modify Index: 0

$ nomad job run -var="image_tag=f6530cb59ac3e018ba3814f000f265a7c52f387c" nomad/nginx-app.nomad.hcl
==> 2027-01-01T17:11:09Z: Monitoring evaluation "3acacbff"
    2027-01-01T17:11:09Z: Allocation "25246355" created: node "ecf986e7", group "web"
    2027-01-01T17:11:10Z: Allocation "25246355" status changed: "pending" -> "running" (Tasks are running)
==> 2027-01-01T17:11:10Z: Monitoring deployment "f82b0b67"
...
2027-01-01T17:11:29Z
ID          = f82b0b67
Job ID      = nginx-app
Job Version = 0
Status      = successful
Description = Deployment completed successfully

Deployed
Task Group  Auto Revert  Desired  Placed  Healthy  Unhealthy  Progress Deadline
web         true         1        1       1        0          2027-01-01T17:21:27Z

$ nomad job status nginx-app
ID            = nginx-app
Name          = nginx-app
Type          = service
Datacenters   = dc1
Status        = running

Summary
Task Group  Queued  Starting  Running  Failed  Complete  Lost  Unknown
web         0       0         1        0       0         0     0

Allocations
ID        Node ID   Task Group  Version  Desired  Status   Created  Modified
25246355  ecf986e7  web         0        run      running  20s ago  2s ago
```

Consul health check and live HTTP check on the dynamically allocated host port (`29436`):

```json
$ curl -fsS http://127.0.0.1:8500/v1/health/service/nginx-app | jq '.[0] | {Service: .Service.Service, Port: .Service.Port, Checks: [.Checks[] | {CheckID, Status, Output}]}'
{
  "Service": "nginx-app",
  "Port": 29436,
  "Checks": [
    {
      "CheckID": "serfHealth",
      "Status": "passing",
      "Output": "Agent alive and reachable"
    },
    {
      "CheckID": "_nomad-check-a4a6667fa6575b1e7f9a664946ed720a37dc78501df87d917f8e838afb2ae756",
      "Status": "passing",
      "Output": "HTTP GET http://127.0.0.1:29436/healthz: 200 OK Output: ok\n"
    }
  ]
}
```

---

## Task 6 — Log Aggregation with Grafana Loki

Committed [`monitoring/loki-config.yaml`](monitoring/loki-config.yaml), [`monitoring/promtail-config.yaml`](monitoring/promtail-config.yaml), [`monitoring/docker-compose.yaml`](monitoring/docker-compose.yaml), and [`monitoring/loki_setup.md`](monitoring/loki_setup.md).

Promtail discovers Docker containers via `/var/run/docker.sock`, reads `/var/lib/docker/containers`, and attaches `job`, `container`, `nomad_alloc_id`, `service`, and `stream` labels.

```bash
docker compose -f monitoring/docker-compose.yaml up -d
```

After sending `200` requests to `/` and deliberate `404` requests to `/missing-path` and `/not-found-test`, querying Loki confirmed structured filtering of non-200 access logs:

```logql
{job="nginx-app"} | pattern `<ip> - <user> [<ts>] "<method> <path> <proto>" <status> <bytes> "<ref>" "<ua>"` | status != 200
```

```text
172.17.0.1 - - [31/Dec/2026:01:11:47 +0000] "GET /not-found-test HTTP/1.1" 404 146 "-" "curl/8.18.0"
172.17.0.1 - - [31/Dec/2026:01:11:47 +0000] "GET /missing-path HTTP/1.1" 404 146 "-" "curl/8.18.0"
```

![Grafana Explore showing non-200 NGINX access logs in Loki](docs/screenshots/grafana-explore-loki.png)

Full setup steps, label mappings, and LogQL results are recorded in [`monitoring/loki_setup.md`](monitoring/loki_setup.md).

---

## Troubleshooting

Below are actual failures encountered while building and verifying this pipeline and how each was resolved:

1. **GHCR `publish` job failed with `error from registry: denied` on manifest push**
   - **Symptom**: On the initial `main` workflow run (`52874583609`), `docker/login-action` succeeded and all 12 layers pushed to `ghcr.io/sairaviteja6/devops-intern-final`, but `docker push` exited `1` with `error from registry: denied` (leaving an untagged manifest in GHCR).
   - **Cause**: On Ubuntu 26.04 runners using Docker 29 with the containerd image store, `docker save` -> `docker load` -> `docker push` produces an OCI image index / attestation reference rejected by GHCR without attestation permissions.
   - **Resolution**: Switched the `publish` job in `.github/workflows/ci.yml` to `docker/build-push-action@v7` with `provenance: false` and `sbom: false`, resulting in a clean green push of both `:<sha>` and `:latest`.

2. **Loki container stayed `unhealthy` (`exec: "/bin/sh": stat /bin/sh: no such file or directory`)**
   - **Symptom**: `docker compose up -d` failed with `dependency failed to start: container monitoring-loki is unhealthy`.
   - **Cause**: `grafana/loki:3.6.11` uses a minimal distroless image containing no `/bin/sh` or `wget`, so a `CMD-SHELL` healthcheck could never run.
   - **Resolution**: Removed the shell healthcheck from `loki` in `monitoring/docker-compose.yaml` and used `depends_on: [loki]` so Promtail and Grafana wait/retry against Loki's HTTP endpoint cleanly.

3. **Hadolint failed on `app/Dockerfile` with `DL3025` and `DL3066`**
   - **Symptom**: `hadolint app/Dockerfile` flagged `DL3025` (shell-form arguments in `HEALTHCHECK CMD`) and `DL3066` (non-numeric `USER nginx`).
   - **Resolution**: Changed `HEALTHCHECK CMD` to JSON exec notation (`CMD ["wget", "-q", "-O", "/dev/null", "http://127.0.0.1:8080/healthz"]`) and set `USER 101:101`.

4. **Docker Hub `httpReadSeeker: connection reset by peer` on WSL2**
   - **Symptom**: Initial `docker pull nginx:1.27-alpine` failed repeatedly with TLS connection resets during parallel blob downloads.
   - **Resolution**: Configured `containerd` with `GODEBUG=http2client=0` and `/etc/docker/daemon.json` with `"features": {"containerd-snapshotter": false}`, `"max-concurrent-downloads": 1`, and `"registry-mirrors": ["https://mirror.gcr.io"]`, which also enabled standard `/var/lib/docker/containers` JSON log scraping for Promtail.

5. **Promtail Nomad label mismatch (`com.hashicorp.nomad.job_name` absent)**
   - **Symptom**: Initial Promtail relabeling could not match `job="nginx-app"` via `com.hashicorp.nomad.job_name`.
   - **Cause**: `docker inspect` revealed Nomad 2.1.1 attaches `com.hashicorp.nomad.alloc_id` and names containers `nginx-<alloc_id>` rather than adding `job_name` labels.
   - **Resolution**: Updated `monitoring/promtail-config.yaml` to combine `com.hashicorp.nomad.alloc_id` with container name `nginx-.*` to populate `job="nginx-app"` and `service="nginx-app"`.

---

## Known Limitations

- **Single-node dev agents**: Nomad and Consul run with `-dev` flags (in-memory state, no Raft HA quorum, no ACLs, and no gossip encryption or mTLS). Production requires multi-server clusters with persistent storage, ACL tokens, and TLS.
- **No TLS termination**: NGINX serves plain HTTP on port `8080` behind Nomad's dynamic host port. Production should place a TLS-terminating reverse proxy or service mesh in front of the Nomad allocation.
- **Grafana anonymous Admin access**: `monitoring/docker-compose.yaml` sets `GF_AUTH_ANONYMOUS_ENABLED=true` with `Admin` role strictly for local reproducibility. Production deployments must disable anonymous auth and enforce OIDC/OAuth + RBAC.
- **Local filesystem Loki storage**: Loki stores chunks and TSDB indexes on a single-node Docker volume without object storage (S3/GCS), compactor retention enforcement, or horizontal ring replication.
- **Mutable default tag in HCL variable**: `nomad/nginx-app.nomad.hcl` defaults `image_tag` to `"latest"` for convenience; production deployments must always pass an immutable commit SHA or release tag via `-var="image_tag=<sha>"`.

# Grafana Loki Log Aggregation Setup

This document records how the Loki, Promtail, and Grafana stack was deployed, the label schema applied to container logs, the LogQL queries used to validate NGINX access-log ingestion, and the issues encountered and resolved during setup.

## 1. Starting the Monitoring Stack

All configuration files are committed under `monitoring/`:
- `monitoring/loki-config.yaml` — Loki v3.6.11 single-binary configuration using local filesystem storage and `tsdb` schema (`v13`).
- `monitoring/promtail-config.yaml` — Promtail v3.6.11 configuration using Docker service discovery (`unix:///var/run/docker.sock`) to scrape container stdout/stderr logs.
- `monitoring/docker-compose.yaml` — Brings up `loki` (`:3100`), `promtail`, and `grafana` (`:3000`).

Start the stack from `monitoring/`:

```bash
cd monitoring
docker compose up -d
```

Verify Loki readiness and Grafana health:

```bash
curl -fsS http://localhost:3100/ready
# Output: ready

curl -fsS http://localhost:3000/api/health
# Output: {"commit":"a26b9d592b2d3309834ae1e59f061fe4d10508f2","database":"ok","version":"11.6.16"}
```

Register Loki as the default Grafana datasource:

```bash
curl -fsS -X POST -H "Content-Type: application/json" \
  -d '{"name":"Loki","type":"loki","access":"proxy","url":"http://loki:3100","isDefault":true}' \
  http://localhost:3000/api/datasources
```

## 2. Applied Label Schema

Promtail scrapes Docker container logs via `docker_sd_configs` and applies `relabel_configs` to extract:

| Label | Source | Example Value |
| :--- | :--- | :--- |
| `job` | Normalized to `nginx-app` for Nomad `nginx-*` allocations (falls back to Compose service or container name) | `nginx-app` |
| `container` | `__meta_docker_container_name` (leading `/` stripped) | `nginx-6f44c7f5-dfcf-dce7-36de-3289295e3763` |
| `nomad_alloc_id` | Docker label `com.hashicorp.nomad.alloc_id` set by Nomad's Docker driver | `6f44c7f5-dfcf-dce7-36de-3289295e3763` |
| `service` | Normalized to `nginx-app` for Nomad allocations (or Compose service name) | `nginx-app` |
| `stream` | `__meta_docker_container_log_stream` | `stdout` |

Confirmed discovered labels via `GET http://localhost:3100/loki/api/v1/labels`:

```json
{
  "status": "success",
  "data": [
    "container",
    "job",
    "nomad_alloc_id",
    "service",
    "service_name",
    "stream"
  ]
}
```

## 3. Traffic Generation & LogQL Verification

After looking up the dynamic host port registered in Consul (`28471` during verification), both `200` and deliberate `404` requests were sent:

```bash
PORT="$(curl -fsS http://127.0.0.1:8500/v1/health/service/nginx-app | jq -r '.[0].Service.Port')"
for _ in 1 2 3; do
  curl -s -o /dev/null -w "GET / -> %{http_code}\n" "http://127.0.0.1:${PORT}/"
done
curl -s -o /dev/null -w "GET /missing-path -> %{http_code}\n" "http://127.0.0.1:${PORT}/missing-path"
curl -s -o /dev/null -w "GET /not-found-test -> %{http_code}\n" "http://127.0.0.1:${PORT}/not-found-test"
```

### Query 1 — Isolate all NGINX application logs

```logql
{job="nginx-app"}
```

Confirmed streams include `job="nginx-app"`, `service="nginx-app"`, `container="nginx-6f44c7f5-dfcf-dce7-36de-3289295e3763"`, and `nomad_alloc_id="6f44c7f5-dfcf-dce7-36de-3289295e3763"`.

### Query 2 — Filter NGINX access logs for non-200 HTTP status codes

```logql
{job="nginx-app"} | pattern `<ip> - <user> [<ts>] "<method> <path> <proto>" <status> <bytes> "<ref>" "<ua>"` | status != 200
```

Observed matching log lines returned by Loki (`/loki/api/v1/query_range`):

```text
172.17.0.1 - - [31/Dec/2026:01:11:47 +0000] "GET /not-found-test HTTP/1.1" 404 146 "-" "curl/8.18.0"
172.17.0.1 - - [31/Dec/2026:01:11:47 +0000] "GET /missing-path HTTP/1.1" 404 146 "-" "curl/8.18.0"
```

A Grafana Explore screenshot demonstrating this non-200 LogQL query is saved at [`docs/screenshots/grafana-explore-loki.png`](../docs/screenshots/grafana-explore-loki.png).

## 4. Problems Hit and Resolutions

1. **Loki container marked `unhealthy` due to distroless base image (`no such file or directory: /bin/sh`)**
   - **Symptom**: `docker compose up -d` failed with `dependency failed to start: container monitoring-loki is unhealthy`, and `docker inspect` showed `exec: "/bin/sh": stat /bin/sh: no such file or directory`.
   - **Cause**: `grafana/loki:3.6.11` uses a minimal distroless image without `/bin/sh` or `wget`, so a shell-based `healthcheck` in `docker-compose.yaml` could not execute.
   - **Fix**: Removed the `CMD-SHELL` healthcheck from the `loki` service and used `depends_on: [loki]`, allowing Promtail and Grafana to retry connections until Loki finishes startup.

2. **Nomad Docker driver label schema mismatch in Promtail relabeling**
   - **Symptom**: Initial Promtail relabel rules looked for `com.hashicorp.nomad.job_name` and `com.hashicorp.nomad.task_name`, which Nomad v2.1.1's Docker driver did not attach to the container.
   - **Cause**: `docker inspect` on the Nomad-managed container showed Nomad sets `com.hashicorp.nomad.alloc_id` and names the container `nginx-<alloc_id>`.
   - **Fix**: Updated `monitoring/promtail-config.yaml` to match `__meta_docker_container_label_com_hashicorp_nomad_alloc_id` combined with `container` matching `nginx-.*` to assign `job="nginx-app"` and `service="nginx-app"` alongside `nomad_alloc_id` and `container`.

3. **NGINX `/healthz` probes drowning out application access logs**
   - **Symptom**: Consul's 10-second `/healthz` check would dominate access logs in Loki.
   - **Fix**: Configured `access_log off;` exclusively on `location = /healthz` in `app/nginx.conf`, keeping `/` and `404` traffic clear in Loki while still logging server errors to stderr.

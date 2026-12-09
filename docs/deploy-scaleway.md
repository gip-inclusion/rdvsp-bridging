# Deploying on Scaleway

## Current deployment (2026-10-20)

- Project **nova**, Serverless Container **`rdvsp-bridging`** in namespace `nova` (1 instance, 1 GB, 560 mVCPU,
  HTTPS only, startup/liveness probes on `/up`).
- URL: <https://pont-rdv.inclusion.gouv.fr> (CNAME in `gip-inclusion/infrastructure`). The container's own URL,
  <https://novarw2u9ckv-rdvsp-bridging.functions.fnc.fr-par.scw.cloud>, stays accepted (`BRIDGE_ALLOWED_HOSTS`):
  the agents connected before the domain, the RDVs RDV-SP exported through it and the Pipedrive webhook use it.
- Image: `rg.fr-par.scw.cloud/nova-container-registry/rdvsp-bridging:latest`.
- Database `rdvsp_bridging` (user `rdvsp_bridging`, `permission=all` on that database only) on the shared
  **`proto-db`** instance (PostgreSQL 16).
- Secrets are Scaleway *secret* environment variables; the only other copy is the git-ignored `.env.scaleway` on
  Louis-Jean's machine (keep it somewhere safe: the encryption keys can't be recovered from Scaleway).
- Deploys: `make deploy` locally (`scw registry login`, `SCW_REGISTRY=rg.fr-par.scw.cloud/nova-container-registry`), or
  the CI `deploy` job on every push to `main` once the repository has `SCW_ACCESS_KEY` / `SCW_SECRET_KEY`
  (`SCW_ORG_ID`, `SCW_PROJECT_ID`, `SCW_REGISTRY` are already set). Merge by hand: a merge by Dependabot's auto-merge
  doesn't trigger the job. Both wait for the new revision, then run `bin/smoke-test` on the container's
  `BRIDGE_BASE_URL` and its Scaleway URL (also `make smoke`): a failure turns the job red but doesn't roll back.
- Alerts (an account failing, RDV-SP no longer polling a connection) reach Sentry (`SENTRY_DSN` is set). No e-mail
  yet: neither `SMTP_*` nor `ALERT_EMAIL` are set (no TEM domain in nova), and without `SMTP_ADDRESS` the bridge
  doesn't try to send any.

The rest of this page is the generic procedure.

Target (decided 2026-10-19): **Serverless Container** (min 1 instance: Pipedrive webhooks and the GoodJob cron run
in the web process) + **Managed Database for PostgreSQL**. Everything is configured through environment variables.

## 1. Database

- Create a Managed PostgreSQL instance (PostgreSQL 16 or 17, smallest node is plenty) and a database
  `rdvsp_bridging`.
- `DATABASE_URL=postgres://USER:PASSWORD@HOST:PORT/rdvsp_bridging?sslmode=require`
- Migrations run at container start (`bin/docker-entrypoint` → `db:prepare`).

## 2. Image

Serverless Containers run **linux/amd64**:

```bash
docker build --platform linux/amd64 -t rg.fr-par.scw.cloud/<namespace>/rdvsp-bridging:$(git rev-parse --short HEAD) .
docker login rg.fr-par.scw.cloud -u nologin --password-stdin <<< "$SCW_SECRET_KEY"
docker push rg.fr-par.scw.cloud/<namespace>/rdvsp-bridging:<tag>
```

## 3. Container

- Port: `8080` (Scaleway sets `PORT`, which is reserved), min scale **1**, max scale 1 for now (GoodJob runs in-process; more instances are
  fine for jobs but not needed).
- Health check: `GET /up`.
- Custom domain with HTTPS: a CNAME to the container's URL, then
  `scw container domain create container-id=<id> hostname=<domain>` once it resolves (Scaleway checks it and issues
  the certificate). TLS ends at Scaleway; the app assumes SSL.

### Environment variables

| Variable | Notes |
|---|---|
| `DATABASE_URL` | see above |
| `SECRET_KEY_BASE` | `openssl rand -hex 64` |
| `ACTIVE_RECORD_ENCRYPTION_PRIMARY_KEY`, `..._DETERMINISTIC_KEY`, `..._KEY_DERIVATION_SALT` | `bin/rails db:encryption:init`; **losing them loses every stored Pipedrive token** |
| `BRIDGE_BASE_URL` | public `https://…` URL; its host is accepted in production, it is the base of every URL shown or registered, and enables Pipedrive webhook subscription at onboarding |
| `BRIDGE_ALLOWED_HOSTS` (optional) | other hosts accepted in production, comma-separated. Keep a host the bridge was reached at for as long as RDV-SP may use it (`DECISIONS.md` 34). Onboarding replaces this bridge's webhooks on all its hosts |
| `ADMIN_PASSWORD` | HTTP basic auth for `/admin` (user `admin`) |
| `ALERT_EMAIL` | our address for sync alerts |
| `MAIL_FROM` | sender address (default `ne-pas-repondre@inclusion.gouv.fr`) |
| `SMTP_ADDRESS`, `SMTP_PORT`, `SMTP_USERNAME`, `SMTP_PASSWORD` | Scaleway TEM: `smtp.tem.scaleway.com`, `587`, project ID, secret key |
| `RDVSP_URL`, `RDVSP_OAUTH_CLIENT_ID`, `RDVSP_OAUTH_CLIENT_SECRET` (optional) | RDV-SP and the OAuth application its developers registered for the bridge (redirect `<BRIDGE_BASE_URL>/rdvsp/callback`); the usager import stays hidden without all three |
| `PIPEDRIVE_APP_CLIENT_ID`, `PIPEDRIVE_APP_CLIENT_SECRET` (optional) | the bridge's private app in Pipedrive's Developer Hub (callback `<BRIDGE_BASE_URL>/pipedrive/app/callback`, link action `<BRIDGE_BASE_URL>/pipedrive/prendre-rdv` with its JWT secret left empty); the "Prendre RDV" button also needs the `RDVSP_*` variables (`docs/pipedrive-rdv-plan-button.md`) |
| `SENTRY_DSN` (optional) | `send_default_pii` is off: request bodies can contain usager data |
| `RAILS_LOG_LEVEL` (optional) | default `info` |

Secrets go in the container's **secret** environment variables, not plain ones.

## 4. Onboarding after deploy

1. `/admin` → "Connecter un compte Pipedrive" with an admin API token (creates the "RDV Service Public" activity
   type and the webhook, since `BRIDGE_BASE_URL` is https).
2. Account page → "Connecter un utilisateur Pipedrive" → credentials page (password shown once).
3. In RDV-SP, as that agent: *Synchronisation d’agenda → Connecter mon agenda via Caldav*, paste the URL,
   username and password, pick the "Pipedrive – …" calendar. RDV-SP then sends every RDV of the agent from two weeks
   back: the bridge ignores them, since the agent usually has them already (`docs/preexisting-rdvs.md`). Tell the agent
   to **wait a minute before booking a test RDV**, otherwise it is ignored too.
4. Check the connection page: "Dernier passage de RDV-SP" should update within 10 minutes in the daytime, and "Rendez-vous reçus de
   RDV-SP" should count the existing RDVs as ignored. If they were pushed instead (an export delayed by RDV-SP), use
   "Ignorer les RDV reçus avant…"; an RDV ignored by mistake can be released with "Transmettre quand même".

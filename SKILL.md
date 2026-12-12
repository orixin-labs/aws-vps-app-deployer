---
name: aws-vps-app-deployer
description: Deploy or migrate Next.js and Node.js applications onto Joash N. Baroi's AWS Lightsail or EC2 Linux VPS (Ubuntu 26.04.1 LTS, 4GB RAM + 12GB Swap = 16GB virtual memory, Docker Compose, Host PostgreSQL 19, Caddy reverse proxy, Cloudflare DNS/TLS, and encrypted R2 backups). Use whenever setting up a new app repo or migrating an existing app to AWS VPS.
---

# AWS VPS Application Deployer (`aws-vps-app-deployer`)

Use this runbook for both **new repository VPS setups** and **existing app migrations** (such as moving from Vercel or another host) to the `orixin-core` AWS VPS fleet.

## 0. Mandatory Pre-Deployment Discovery (ASK FIRST)

Before generating or executing deployment steps for a target project, **ask Joash** for any missing details among these items[cite: 6]:

1. **Target Host Port (Ask Explicitly):** Ask which internal loopback port (`127.0.0.1:<PORT>`) the project should use according to the Port Allocation Map[cite: 6]:
   - `3000–3010`: System & core services (`3001` Umami)[cite: 6]
   - `3011–3020`: Own projects (`*.orixinlabs.com`, `*.primaxag.com`, `*.gojomart.com`)[cite: 6]
   - `3021+`: Client projects (`3022` PrarthonaPotro) — never hardcode a specific client site name into the rule; always confirm the exact port with Joash first[cite: 6]
2. **Workload Memory Profile (Ask or Confirm):** Choose based on the project's runtime profile on `4GB` physical RAM + `12GB` Swap (`16GB` total virtual memory)[cite: 6]:
   - **Lightweight Web App:** `mem_limit: 768m` (standard Next.js web/foundation/marketing apps)[cite: 6]
   - **Heavy / Media / PDF / E-commerce App:** `mem_limit: 1536m` (PDF/WeasyPrint/Puppeteer/media pipelines or storefront workloads)[cite: 6]
3. **Database & Domain Details:** Confirm the target domain/subdomain, dedicated PostgreSQL database/user name (if using host PostgreSQL 19), and required `.env` variables[cite: 6].

## 1. Environment & Architecture Baseline

- **OS & Resources:** Ubuntu `26.04.1 LTS` (64-bit), user `orixin` (passwordless `sudo` enabled), timezone `Asia/Dhaka (+0600)`, `4GB` RAM + `12GB` Swap (`16GB` total virtual memory)[cite: 6].
- **App Directory:** `/opt/apps/<app-slug>/` containing `docker-compose.yml`, `Dockerfile`, `.env`, `prisma/`, and synced application files[cite: 6].
- **Host PostgreSQL 19 Networking:**
  - Create a dedicated role and database per project (never use the `postgres` superuser in app `.env` files)[cite: 6]:
    ```sql
    CREATE USER <db_user> WITH PASSWORD '<strong_password>';
    CREATE DATABASE <db_name> OWNER <db_user>;
    ```
  - Ensure `/etc/hosts` contains `127.0.0.1 host.docker.internal` so host CLI tools resolve the same `DATABASE_URL` as containers[cite: 6].
  - In `docker-compose.yml`, include `extra_hosts: ["host.docker.internal:host-gateway"]` and bind the app port strictly to `127.0.0.1:<PORT>:3000`[cite: 6].
- **Next.js & Runtime Standards:**
  - Use `output: "standalone"` and `images: { unoptimized: true }` in `next.config.*` (serve assets via Cloudflare R2; avoid local container disk persistence)[cite: 6].
  - Use Next.js 16 `src/proxy.ts` for routing/guards (never legacy `middleware.ts`), and never use `export const runtime = 'edge'`[cite: 6].
  - Reload `.env` changes with `docker compose up -d` (never `docker compose restart` alone)[cite: 6].
  - Run Prisma commands on the **VPS host** inside `/opt/apps/<app-slug>/` (never inside the slim `nextjs` runner container)[cite: 6]:
    ```bash
    cd /opt/apps/<app-slug> && npx prisma migrate deploy
    ```

## 2. Standard Templates

### `Dockerfile` (Next.js Standalone)
```dockerfile
FROM node:22-alpine AS base

FROM base AS deps
RUN apk add --no-cache libc6-compat
WORKDIR /app
COPY package.json package-lock.json* pnpm-lock.yaml* yarn.lock* ./
RUN \
  if [ -f pnpm-lock.yaml ]; then corepack enable pnpm && pnpm i --frozen-lockfile; \
  elif [ -f package-lock.json ]; then npm ci; \
  elif [ -f yarn.lock ]; then yarn --frozen-lockfile; \
  else npm i; \
  fi

FROM base AS builder
WORKDIR /app
COPY --from=deps /app/node_modules ./node_modules
COPY . .
ENV NEXT_TELEMETRY_DISABLED=1
RUN \
  if [ -f pnpm-lock.yaml ]; then corepack enable pnpm && pnpm run build; \
  elif [ -f yarn.lock ]; then yarn run build; \
  else npm run build; \
  fi

FROM base AS runner
WORKDIR /app
ENV NODE_ENV=production
ENV NEXT_TELEMETRY_DISABLED=1
RUN addgroup --system --gid 1001 nodejs && adduser --system --uid 1001 nextjs

COPY --from=builder /app/public ./public
COPY --from=builder --chown=nextjs:nodejs /app/.next/standalone ./
COPY --from=builder --chown=nextjs:nodejs /app/.next/static ./.next/static

USER nextjs
EXPOSE 3000
ENV PORT=3000
ENV HOSTNAME="0.0.0.0"
CMD ["node", "server.js"]
```

### `docker-compose.yml`
```yaml
services:
  app:
    build:
      context: .
      dockerfile: Dockerfile
    container_name: <app-slug>-app
    restart: unless-stopped
    mem_limit: 768m # Use 768m for Lightweight Web App or 1536m for Heavy/Media/PDF/E-commerce App
    env_file:
      - .env
    environment:
      NODE_ENV: production
      PORT: "3000"
      HOSTNAME: "0.0.0.0"
      AUTH_TRUST_HOST: "true"
    extra_hosts:
      - "host.docker.internal:host-gateway"
    ports:
      - "127.0.0.1:<HOST_PORT>:3000"
```

### `/etc/caddy/Caddyfile` Block
```caddy
<DOMAIN> {
    encode zstd gzip
    @static path /_next/static/*
    header @static Cache-Control "public, max-age=31536000, immutable"
    reverse_proxy 127.0.0.1:<HOST_PORT>
}
```

### GitHub Actions Workflow (`.github/workflows/deploy.yml`)
```yaml
name: Deploy to AWS VPS

on:
  push:
    branches: [main]

jobs:
  deploy:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v5

      - name: Sync project files to VPS
        uses: Burnett01/rsync-deployments@v8
        with:
          switches: -avz --delete --exclude .git --exclude .env --exclude node_modules --exclude .next
          path: ./
          remote_path: /opt/apps/<app-slug>/
          remote_host: ${{ secrets.VPS_HOST }}
          remote_user: ${{ secrets.VPS_USER }}
          remote_key: ${{ secrets.VPS_SSH_KEY }}

      - name: Build, migrate, and restart container
        uses: appleboy/ssh-action@v1.2.0
        with:
          host: ${{ secrets.VPS_HOST }}
          username: ${{ secrets.VPS_USER }}
          key: ${{ secrets.VPS_SSH_KEY }}
          script: |
            set -e
            cd /opt/apps/<app-slug>
            docker compose build
            docker compose up -d
            docker image prune -f
```

## 3. Execution & Verification Sequence

1. Keep Cloudflare DNS **Grey Cloud (DNS Only)** while issuing the initial Caddy certificate, then switch to **Orange Cloud (Proxied)** with SSL/TLS set to **Full (strict)**[cite: 6].
2. Validate and reload Caddy: `sudo caddy validate --config /etc/caddy/Caddyfile && sudo systemctl reload caddy`[cite: 6].
3. Verify container health and HTTP response: `docker compose ps && curl -fsSI https://<DOMAIN> | head -n 1`[cite: 6].
4. If startup fails or returns `502`, inspect `docker compose logs --tail=80` and verify `127.0.0.1:<HOST_PORT>` is listening on the host[cite: 6].


## 4. Optional: Umami Analytics Integration (Next.js App Router)

Standardised, zero-dependency integration for self-hosted Umami on the Orixin Core fleet.

### 4.1 Default Endpoint
```
https://analytics.orixinlabs.com/script.js
```
Load with `defer` and a per-project `data-website-id`.

### 4.2 Prerequisites
- Add the website in the Umami dashboard first to obtain its unique `data-website-id`.
- **Never reuse another project's website ID** — each project gets its own.

### 4.3 Injection in App Router Root Layout
In `src/app/layout.tsx` (or equivalent root layout), inject the script once inside `<head>`:

```tsx
export default function RootLayout({ children }: { children: React.ReactNode }) {
  return (
    <html lang="en">
      <head>
        {/* Umami Analytics — inject once per project */}
        <script
          defer
          src="https://analytics.orixinlabs.com/script.js"
          data-website-id="YOUR_UNIQUE_WEBSITE_ID"
        />
      </head>
      <body>{children}</body>
    </html>
  );
}
```

**Before adding:**
- Search the codebase for existing Umami scripts (`analytics.orixinlabs.com`, `data-website-id`, `umami.track`).
- Remove any duplicate or stale script tags to avoid double-tracking.

### 4.4 Verification After Deployment
1. Open the live site in a browser.
2. Open DevTools → Network tab.
3. Filter for `script.js` and `/api/send` requests — both should return `200`.
4. Confirm the visit appears in the Umami dashboard for the project's website ID.

---

## 5. Bundled Examples & Reference Assets

When setting up or migrating a project, inspect the project's existing files and use the matching bundled example instead of inventing config syntax:

- **`examples/next.config.ts.example`**: Use when the target Next.js repository uses `next.config.ts`.
- **`examples/next.config.mjs.example`**: Use when the target Next.js repository uses `next.config.mjs`.
- **`examples/next.config.js.example`**: Use when the target Next.js repository uses `next.config.js`.
- **`examples/env.example`**: Use as the base template when preparing the server `.env` file at `/opt/apps/<app-slug>/.env`.
- **`examples/postgres-setup.sql`**: Use when provisioning a dedicated database role and database on host PostgreSQL 19.
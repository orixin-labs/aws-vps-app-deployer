# AWS VPS Application Deployer

A production-ready runbook, templates, and example assets for deploying Next.js and Node.js applications onto the **Orixin Core** AWS Linux VPS fleet.

---

## What This Is

A complete, battle-tested deployment system that takes you from code to a live, HTTPS-secured application on Ubuntu 26.04 LTS — with Docker Compose, host PostgreSQL 19, Caddy reverse proxy, Cloudflare DNS/TLS, and encrypted R2 backups — in a repeatable, documented way.

**No guessing. No fragile one-off scripts. Just a runbook you can hand to any engineer and get consistent results.**

---

## Target Environment

| Component | Specification |
|-----------|---------------|
| **OS** | Ubuntu 26.04.1 LTS |
| **Memory** | 4 GB RAM + 12 GB Swap = 16 GB virtual |
| **Container Runtime** | Docker Compose |
| **Database** | Host PostgreSQL 19 (not containerized) |
| **Reverse Proxy** | Caddy (automatic HTTPS via Cloudflare) |
| **DNS / TLS** | Cloudflare (proxied, full TLS) |
| **Backups** | Encrypted to Cloudflare R2 |

---

## What's Inside

```
aws-vps-app-deployer/
├── README.md                   # Overview, port map, memory profiles & quick start
├── SKILL.md                    # Core operational runbook + mandatory pre-deployment checks
├── examples/
│   ├── .env.example            # Environment template (uses host.docker.internal for PG)
│   ├── next.config.ts.example  # Standalone output + unoptimized images (TypeScript)
│   ├── next.config.mjs.example # Standalone output + unoptimized images (ESM)
│   ├── next.config.js.example  # Standalone output + unoptimized images (CommonJS)
│   └── postgres-setup.sql      # SQL to provision dedicated role + database on host PG19
```

---

## Quick Start

### 1. Clone and Review the Runbook
```bash
git clone https://github.com/your-org/aws-vps-app-deployer.git
cd aws-vps-app-deployer
cat SKILL.md          # Read this first — it contains mandatory discovery steps
```

#### Local Skill Installation (Windows PowerShell)
Install the skill into your user profile for use with Kilo/Codex:
```powershell
# Initial clone
git clone https://github.com/orixin-labs/aws-vps-app-deployer.git "$env:USERPROFILE\.orixin-skills\aws-vps-app-deployer"

# Update to latest
git -C "$env:USERPROFILE\.orixin-skills\aws-vps-app-deployer" pull
```

### 2. Pick Your Port & Memory Profile
Before anything else, confirm:
- **Port assignment** (see allocation map below)
- **Memory limit** for the container

| App Type | Memory Limit |
|----------|--------------|
| Lightweight web app | `768m` |
| Heavy / Media / PDF / E-commerce | `1536m` |

### 3. Provision the Database
```bash
# On the VPS, as postgres user:
psql -f examples/postgres-setup.sql
```

### 4. Configure the App Repository
Copy the relevant files from `examples/` into your target application:
- `.env.example` → `/opt/apps/<app-slug>/.env` (on VPS)
- `next.config.*.example` → your repo root (match your config format)

### 5. Add GitHub Actions Secrets
In your **target application repository**, add these secrets:
| Secret | Description |
|--------|-------------|
| `VPS_HOST` | VPS IP or hostname |
| `VPS_USER` | SSH user (typically `orixin`) |
| `VPS_SSH_KEY` | Private SSH key for deployment |

### 6. Deploy
Push to `main` — the included workflow handles the rest.

---

## Port Allocation Map

| Range | Purpose | Examples |
|-------|---------|----------|
| **3000–3010** | System & core services | 3001 → Umami analytics |
| **3011–3020** | Own projects (*.orixinlabs.com, *.primaxag.com, *.gojomart.com) | — |
| **3021+** | Client projects | 3022 → PrarthonaPotro |

> **Always confirm the exact port before setup.** No assumptions.

---

## Memory Profiles

| Profile | Limit | Use Case |
|---------|-------|----------|
| **Lightweight** | `768m` | Marketing sites, blogs, dashboards, simple APIs |
| **Heavy** | `1536m` | Media processing, PDF generation, e-commerce, ML inference |

Set `mem_limit` in your `docker-compose.yml` accordingly.

---

## Required Next.js Configuration

All example configs enforce two critical settings for VPS deployment:

```js
// next.config.js / .ts / .mjs
output: 'standalone',        // Produces a self-contained build
images: { unoptimized: true } // No Image Optimization API on VPS
```

Copy the example matching your project's config format.

---

## Environment Variables Template

The `.env.example` uses `host.docker.internal` to reach the **host PostgreSQL 19** from inside containers:

```env
DATABASE_URL=postgresql://<role>:<password>@host.docker.internal:5432/<database>?schema=public
NEXTAUTH_SECRET=<generate-with-openssl-rand-base64-32>
NEXTAUTH_URL=https://<your-domain>
# ...add your app-specific vars below
```

---

## Backup Strategy

- **Frequency**: Daily (configurable via cron)
- **Target**: Encrypted `.sql.gz.age` files to Cloudflare R2
- **Retention**: 30 days default (adjust in runbook)
- **Restoration**: Documented in `SKILL.md` — test it quarterly

---

## Security Notes

- **No database passwords in images** — only in `/opt/apps/<app-slug>/.env` (600 perms)
- **Caddy handles TLS** — no cert management in app code
- **Cloudflare proxy** — hides origin IP, provides WAF, DDoS protection
- **SSH keys only** — password auth disabled on VPS fleet

---

## Optional: Umami Analytics Integration

Self-hosted Umami analytics for Next.js App Router projects on the Orixin Core fleet.

### Default Endpoint
```
https://analytics.orixinlabs.com/script.js
```
Load with `defer` and a per-project `data-website-id`.

### Prerequisites
- Add the website in the Umami dashboard first to obtain its unique `data-website-id`.
- **Never reuse another project's website ID** — each project gets its own.

### Injection in Root Layout (`src/app/layout.tsx`)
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

**Before adding:** Search the codebase for existing Umami scripts (`analytics.orixinlabs.com`, `data-website-id`, `umami.track`) and remove duplicates to avoid double-tracking.

### Verification After Deployment
1. Open the live site in a browser.
2. DevTools → Network → filter for `script.js` and `/api/send` — both should return `200`.
3. Confirm the visit appears in the Umami dashboard for the project's website ID.

---

## Contributing

1. Fork the repo
2. Make changes in a feature branch
3. Test against a staging VPS (not production)
4. Submit a PR with:
   - What changed
   - Why it matters
   - Verification steps taken

---

## License

MIT — use freely in your own projects and client work.

---

## Support

- **Runbook questions**: Open a GitHub Discussion
- **Bug reports**: GitHub Issues with reproduction steps
- **Security issues**: Email security@orixinlabs.com (PGP key in repo)

---

**Built for the Orixin Core fleet. Deploy with confidence.**
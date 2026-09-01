# discourse-landing-pages

Hosts marketing / landing pages inside Discourse at `/lp/<slug>`, bypassing the
Ember frontend (raw HTML, engine mounted via `Discourse::Application.routes.append`
— same technique as `discourse-content-redirector` / `discourse-esp-webhooks`).

Pages are **stored in Postgres and edited from the admin UI**
(`/admin/plugins/landing-pages`). Every **visit** and every **"request a call"
lead** is logged, including **all URL params** the visitor arrived with, user
agent, referrer, IP and time-on-page before the click.

## Install

1. Copy to `discourse/plugins/discourse-landing-pages`, rebuild (dev:
   `bin/rails db:migrate`).
2. **Admin → Settings → Plugins** → enable `landing_pages_enabled` (global master
   switch — off ⇒ every `/lp/*` route 404s).
3. On first boot the built-in **`health-coach-call`** page is seeded (disabled).
   **Admin → Plugins → Landing Pages** → select it → toggle **Enabled** → Save.

## Admin editor — `/admin/plugins/landing-pages`

Left: page list (slug, enabled dot, `Nv · Nl` visit/lead counts). Right: editor.

Per page you control:

| field | notes |
|---|---|
| **slug** | `a-z 0-9 -`, immutable after create. URL is `/lp/<slug>`. |
| **title** | `<title>` tag |
| **enabled** | public switch (needs `landing_pages_enabled` on as well) |
| **robots meta** | default `noindex,nofollow`; also sets `X-Robots-Tag` |
| **phone URL param** | which arrival query param holds the visitor's phone (default `phone`) |
| **call interests** | key + label rows; the only values accepted when a visitor submits interests |
| **HTML body** | everything inside `<body>`, including your own `<style>` |

Buttons: **Save**, **Preview** (`/lp/<slug>?lp_preview=1` — admin-only, not
logged), **Reset to template** (built-in pages only — restores HTML body +
interests), **Delete** (keeps the visit/lead logs).

### HTML body contract

The server wraps your body in `<!doctype><html><head>…</head><body> … </body>`
and appends a fixed **lead-capture `<script>`** (not editable). Your body must
provide the hooks it drives:

- `#lp-widget` — wrapper scrolled into view
- `#lp-start` / `#lp-interests` / `#lp-done` — the three panels (`.hidden` toggled)
- a button with `onclick="lpStart()"` (records the click → `landing_page_leads`)
- inside `#lp-interests`: the `{{interests_checkboxes}}` and `{{phone_line}}`
  placeholders, plus a button with `onclick="lpSendInterests()"`
- `input.lp-int` checkboxes come from `{{interests_checkboxes}}`; an optional
  `#lp-phone` field comes from `{{phone_line}}` when no phone arrived

**Placeholders** substituted per request: `{{interests_cards}}`,
`{{interests_checkboxes}}`, `{{phone_line}}`, `{{visit_token}}`, `{{title}}`.

"Reset to template" always recovers a known-good body for the built-in pages.

## Visitor flow & logging

1. `GET /lp/<slug>?phone=+1555…&utm_source=fb&…` → one row in
   **`landing_page_visits`** (all params as `url_params` jsonb, UA, referrer, IP,
   crawler flag). Preview requests are **not** logged.
2. Visitor taps the call button → one row in **`landing_page_leads`**
   (`status=requested`, `time_on_page_ms`, params copied from the visit) — logged
   even if they never pick interests.
3. Visitor ticks interests + submits → same lead row updated
   (`status=interests_submitted`, `interests` CSV, `interests_at`).

### Tables

- **`landing_pages`** — the editable pages (`slug`, `title`, `enabled`, `robots`,
  `phone_param`, `interests` jsonb, `html_body`, `config` jsonb, audit columns).
- **`landing_page_visits`** — `visit_token`, `page_slug`, `landing_url`,
  `query_string`, `url_params` (jsonb), `referrer`, `user_agent`, `ip`,
  `is_crawler`, `discourse_user_id`, `created_at`.
- **`landing_page_leads`** — `lead_token`, `visit_token`, `visit_id`, `page_slug`,
  `status`, `phone`, `interests` (CSV), `time_on_page_ms`, `url_params` (jsonb),
  `query_string`, `landing_url`, `referrer`, `user_agent`, `ip`,
  `discourse_user_id`, `created_at`, `interests_at`, `updated_at`.

```sql
SELECT id, page_slug, status, phone, interests, time_on_page_ms,
       url_params, created_at, interests_at
FROM landing_page_leads ORDER BY id DESC LIMIT 50;
```

## Endpoints

| method | path | |
|---|---|---|
| GET | `/lp/:slug` | the page (`?lp_preview=1` for admins) |
| POST | `/lp/:slug/lead` | records the call click |
| POST | `/lp/:slug/lead/:token/interests` | records selected interests |
| GET | `/lp/_admin/visits.json` · `/lp/_admin/leads.json` | latest 500 rows, admin only |
| — | `/admin/plugins/landing-pages` + `/admin/landing-pages*.json` | the editor (admin only) |

## Settings

| Setting | Default | Notes |
|---|---|---|
| `landing_pages_enabled` | `false` | global master switch |

Everything else (title, images, copy, robots, interests, per-page enable) is
per-page in the editor. Images: put real `<img src="…">` straight in the HTML
body, or keep the built-in inline SVGs (no external requests).

## Adding a landing page

Just click **New page** in the editor — pick a slug, edit the HTML (start from the
pre-filled widget skeleton), add interests, enable. No code, routes or migrations.

## Notes / deferred

- `html_body` is raw admin-authored HTML/CSS on the forum origin. The editor is
  **admin-only** (not moderators); body capped at 512 KB; `noindex` is the default.
- Phone comes from the arrival URL param only.
- Deferred: HTML version history, duplicate-page button, in-editor iframe preview,
  lead notifications.

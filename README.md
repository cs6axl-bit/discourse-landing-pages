# discourse-landing-pages

Hosts self-contained marketing / landing pages inside Discourse at a dedicated
URL (`/lp/<slug>`), bypassing the Ember frontend — same engine-mount technique as
`discourse-content-redirector` and `discourse-esp-webhooks`.

Every **visit** and every **"request a call" lead** is logged to Postgres,
including **all URL params** the visitor arrived with, user agent, referrer, IP
and time spent on the page before clicking.

## Install

1. Copy this folder to `discourse/plugins/discourse-landing-pages`.
2. Rebuild the app (or in a dev env: `bin/rails db:migrate`).
3. In **Admin → Settings → Plugins**, enable `landing_pages_enabled`.

## Pages

| Slug | URL | Purpose |
|---|---|---|
| `health-coach-call` | `/lp/health-coach-call` | Free consultation call with a professional health coach (aimed at men 50+). |

Example campaign URL:

```
https://your-forum.com/lp/health-coach-call?phone=+15551234567&utm_source=fb&utm_campaign=men50&sub1=abc
```

- The `phone` param (name configurable via `landing_pages_hcc_phone_param`) is what
  the confirmation screen shows back ("we'll call •••••1234") and what gets stored
  on the lead. If it's absent, the confirmation screen asks for a number.
- **All** query params are stored as JSON on both the visit and the lead row.

## Visitor flow

1. `GET /lp/health-coach-call?…` → one row in **`landing_page_visits`** (all params,
   UA, referrer, IP, crawler flag).
2. Visitor taps **"Yes, I'd like a call"** → one row in **`landing_page_leads`**
   (`status = requested`, `time_on_page_ms`, params copied from the visit). This
   happens even if they never continue.
3. Visitor ticks interests (male performance, weight loss, diabetes, brain fog, …)
   and submits → same lead row updated (`status = interests_submitted`,
   `interests`, `interests_at`).

## Tables

### `landing_page_visits` — one row per page view
`visit_token`, `page_slug`, `landing_url`, `query_string`, `url_params` (jsonb),
`referrer`, `user_agent`, `ip`, `is_crawler`, `discourse_user_id`, `created_at`.

### `landing_page_leads` — one row per "request a call" click
`lead_token`, `visit_token`, `visit_id`, `page_slug`, `status`
(`requested` → `interests_submitted`), `phone`, `interests` (CSV),
`time_on_page_ms`, `url_params` (jsonb), `query_string`, `landing_url`,
`referrer`, `user_agent`, `ip`, `discourse_user_id`, `created_at`,
`interests_at`, `updated_at`.

Inspect:

```sql
SELECT id, page_slug, status, phone, interests, time_on_page_ms,
       url_params, created_at, interests_at
FROM landing_page_leads
ORDER BY id DESC
LIMIT 50;
```

## Admin JSON (logged-in admin only)

- `GET /lp/_admin/leads.json`
- `GET /lp/_admin/visits.json`

Returns the latest 500 rows. Anonymous / non-admin requests get a 404.

## Settings

| Setting | Default | Notes |
|---|---|---|
| `landing_pages_enabled` | `false` | Master switch. Off → all routes 404. |
| `landing_pages_hcc_hero_image_url` | `""` | Optional hero photo URL. Blank → inline SVG (no external request). |
| `landing_pages_hcc_coach_image_url` | `""` | Optional coach photo URL. Blank → inline SVG avatar. |
| `landing_pages_hcc_coach_name` | `Coach Marcus Hale` | Name shown in the "Your coach" card. |
| `landing_pages_hcc_phone_param` | `phone` | Query-param name that carries the visitor's phone number. |

## Adding another landing page

1. Add an entry to `LandingPages::PAGES` in
   [`lib/landing_pages/registry.rb`](lib/landing_pages/registry.rb) keyed by a new
   slug, with its `:title`, `:phone_param` and `:interests` list.
2. Add a page module with a `.html(ctx)` method (copy
   [`lib/landing_pages/health_coach_call_page.rb`](lib/landing_pages/health_coach_call_page.rb)).
3. Add the slug → module branch in `LandingPages.render_html`.

No new routes or migrations needed — `/lp/<new-slug>` and the lead endpoints work
automatically, and leads/visits are logged to the same tables (distinguished by
`page_slug`).

## Notes

- Pages send `X-Robots-Tag: noindex` and a `noindex,nofollow` meta tag by default.
  Remove both in the page module if you want the page indexed.
- Phone is taken from the arrival URL param only. A Discourse-user phone lookup
  can be added later behind a setting.
- Lead notifications (email/Slack) are out of scope for this version.

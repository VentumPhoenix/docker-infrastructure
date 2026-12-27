# Fredy

Flat hunting on autopilot: Fredy searches the property portals (ImmoScout24, Immowelt, Kleinanzeigen, WG-Gesucht and more) at a fixed interval, removes duplicates and collects everything in one web UI. A small scorer next to it lets your own LLM (e.g. the [llama-swap](../llama-swap/) stack) rate every new listing against your wishes, shows the score in Fredy, puts the good ones on the watchlist and sends a push.

**Upstream:** [orangecoding/fredy](https://github.com/orangecoding/fredy)

| Service | Purpose |
|---|---|
| `app` | Fredy: search, web UI, travel times, application letters. A small script inlined in the compose file adds the AI score and a 👍 button |
| `scorer` | rates new listings with the LLM (Python script inlined in the compose file) |

Both have their own schedule, so there is no cron job or task scheduler to set up.

## Setup

1. Copy `.env.example` to `.env` and fill in the required block: domain, AI endpoint and key, and your wishes.
2. Deploy the stack via Dockhand.
3. Open the domain, log in with `admin` / `admin` and **change the password at once** (Administration → Users).
4. In the user settings:
   - **Listing details:** switch on the provider details for your portals. Without them the AI often only sees title, price and size.
   - **Travel time:** add your workplace, the AI then takes the commute into account.
   - **Application:** fill in your profile, Fredy then writes a letter for every listing.
   - **Notification channels:** add one of the type *Console*. Every job needs a channel, and this one stays silent, so you only get the pushes of the scorer. Use a Gotify channel instead if you want a push for every single listing.
5. Create a job: run the search on the portal in your browser, sort it by **newest first** and paste the URL. One job can hold several portals.
6. Administration → Execution: set the interval (15–30 minutes is plenty, never below 5) and working hours, e.g. 7:00–22:00.
7. Administration → Users: copy your MCP token, set it as `FREDY_MCP_TOKEN` and redeploy the stack. The scorer log then says `rating with moe`.

## How it works day to day

- **Watchlist = your shortlist.** Everything from `FREDY_AI_MIN_SCORE` points on is there, and with `GOTIFY_URL` and `FREDY_GOTIFY_TOKEN` you also get a push with the reasons and the link.
- **The score is in front of every title** on the listings page: 🟢 for a match (`FREDY_AI_MIN_SCORE`), 🟡 from 40, 🔴 below. Two fields next to the grid/table switch show only listings from a certain score on and put the best ones first. They work together with Fredy's own filters, and your browser remembers them.
- **Every rated listing carries a note** with score, summary, pros, cons and questions for the landlord. The lines of the scorer start with `[AI]` and get replaced when it rates the listing again.
- **Teach it your taste:** write your own line into the notes of a listing, starting with `+` or `-`, e.g. `- too far from the station` or `+ love the big kitchen`. These lines are included in every later rating.
- **The status counts too:** applied, accepted and rejected all mean that you wanted the place. Rejected is the landlord's no in Fredy, so use a `-` line for places you don't like.
- **Changed your mind?** Edit `FREDY_AI_PREFERENCES` and redeploy: the scorer then rates the listings of the last 3 days again. Your own lines in the notes stay, and you only get a push for listings that weren't a match before.
- **Applying = 👍.** The button is on every card and on the listing page that a push opens. One tap copies the finished letter, marks the listing as applied and opens the ad, on ImmoScout24 right in the contact form. Paste, check, send. The letter is Fredy's own from your profile, plus two or three sentences of the AI on why this home suits you (the `[AI] ✉` line of the note, edit it there if you like).
- **Sending stays your job, on purpose:** the portals need your login, block bots, and automated messages get accounts banned. Stay logged in to the portals on your phone, that saves most of the typing.

## Notes

- **Login:** Fredy has its own login, but starts with a publicly known one and stores its tokens in plain text, so Authentik sits in front (`npm.proxy.auth_request: "authentik"`). Without the `authentik` variant of NPMplus the label is ignored: change the password right after the first start.
- **Where to run it:** many portals block the IP addresses of data centers. Fredy finds the most from a home connection, e.g. on a machine connected through the [remote-host](../remote-host/) stack. The AI endpoint can be anywhere, it is addressed by its public domain.
- **Terms of the portals:** ImmoScout24 forbids automated queries in its terms, other portals have similar rules. Whether you use it is your decision; keep the interval long and the use private.
- **Model:** `moe` (Qwen4 35B) of the llama-swap stack is a good fit, no extra model is needed. The scorer works through all new listings in one go, so llama-swap loads the model once per batch, but it does replace another big model that is loaded at that moment.
- **Warm or cold rent:** portals usually state the basic rent. The scorer tells the model a rough total rent (3 EUR per m² for heating and utilities), so a limit for the warm rent works. If a listing names the real costs, those count.
- **What the AI sees:** the listing, your wishes and your `+`/`-` lines. Other notes and your application profile are not sent, the letter is put together in your browser. Listings are written by strangers, so the model gets no tools and its answer only ever becomes a note, a score and a push.
- **Network:** `app` is in `egress` for the portals, `scorer` for the AI endpoint and Gotify. The scorer reaches Fredy only through the `internal` network, over the MCP API that Fredy documents.
- **No data of its own:** the scorer keeps nothing outside Fredy. The last `[AI]` line (`wishes …`) is a fingerprint of your wishes and the prompt; a listing is rated again when it no longer matches. To rate a single listing again, delete its `[AI]` lines and restart the scorer. It looks at listings of the last 3 days and reads feedback from the newest 1000 listings, plus those with a status. Put lasting lessons into `FREDY_AI_PREFERENCES`.
- **Deleting with the score filter:** Fredy doesn't know the filter, its *Delete all matching listings* would also delete the hidden ones. The script therefore blocks that button until the filter is back to *AI: all*.
- **Health:** the scorer turns unhealthy when no round succeeded for 30 minutes, e.g. because the AI server is off. Its log says why, and it catches up on its own.
- **Backup:** everything is in the volume `app-data` (SQLite), including tokens in plain text. Fredy can also create backups itself (Administration → Backup & restore).
- **Updates:** Fredy releases every few days, the scorer parses its answers, and the script for the score and the 👍 builds on its web UI. After changing the version, check the scorer log and the listings page once. If the script no longer fits, only its additions are missing, the ratings are still in the notes.

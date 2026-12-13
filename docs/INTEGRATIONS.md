# Calendar integrations: design note (2 Dec 2026)

Ashish's meetings and many tasks live in **Google Calendar**. Yapi is
local-first: on-device speech, on-device parsing, no account, no required
cloud. This note compares three ways to show his calendar in Yapi.

## What shipped: optional EventKit read (Mac Calendar store)

- Settings → Mac Calendar → "Show my Mac Calendar events in Today (read only)".
  **Off by default.** Turning it on triggers the normal macOS Calendar
  permission prompt (`requestFullAccessToEvents`).
- If his Google account is added in **System Settings → Internet Accounts →
  Google → Calendars**, macOS itself syncs Google Calendar into the Mac
  Calendar store. Yapi then sees those events through EventKit. **Yapi never
  signs in to Google and holds no token, key or secret.**
- Read only: Yapi never creates, edits or deletes events. Events are read
  for the day being shown and are **not copied into Yapi's store**.
- Shown in Today as "From your calendar" (time, colour, title, calendar
  name), below the day's timeline, separate from Yapi tasks. On today, events
  that have ended are left out (all-day ones stay) and after three the rest
  fold under "and N more". No check boxes, no shame.
- Data leaving the Mac because of Yapi: **none**. (Apple's own Calendar sync
  with Google happens whether Yapi exists or not.)
- Entitlement added: `com.apple.security.personal-information.calendars`;
  `NSCalendarsFullAccessUsageDescription` in Info.plist.
- Not yet: the Calendar week/month view does not show these events; no writing. Not compiled or run on the Mac when this was written (Mac offline).

## Option B, later and optional: Google Calendar OAuth inside Yapi

- Yapi would talk to the Google Calendar API directly with his OAuth token,
  stored in the Keychain.
- Pros: works even if Google isn't added to the Mac; could create events from
  a capture ("meeting with Prem Friday 3pm") if he explicitly asks.
- Cons: Yapi needs a Google Cloud OAuth client, a sign-in flow, network
  access, token refresh, and Google's verification for calendar scopes. Event
  data goes Mac ↔ Google directly (no third party), but Yapi becomes a
  networked app. More code, more to secure.
- Only worth it if he can't or won't add Google to Internet Accounts.

## Option C: Composio (or similar hosted connectors)

- A third-party hosted service brokers OAuth and calls Google for you, usually
  driven by an API key and an agent framework.
- Not local-first: his calendar data and the OAuth grant pass through and live
  on another company's servers; Yapi would need an API key/secret in the app or
  a backend; it adds a paid/metered dependency and an account.
- Useful for cloud agents automating many SaaS tools. Wrong fit for a private,
  on-device, menu-bar ADHD app.

## Recommendation

1. Add Google to **System Settings → Internet Accounts** on the Mac (Apple's
   own sync), then turn on the Yapi toggle. Meetings appear in Today, read only,
   nothing leaves the Mac because of Yapi.
2. If writing to Google is ever wanted, prefer EventKit writes into the Google
   calendar that is already on the Mac (still no OAuth in Yapi), behind an
   explicit confirm. Not built.
3. Direct Google OAuth only if (1) is impossible.

Update (3 Dec 2026): Ashish asked for Composio as an **optional** path to
*write* events to Google Calendar. It is built as described below, off by
default, and Yapi works fully without it. EventKit (read only) stays the
local-first default for seeing events.


## Built: Google Calendar through Composio (optional, off by default)

Ashish asked to add things to Google Calendar from Yapi, through Composio.
It is two Settings toggles, both **off by default**. With both off, nothing
below runs, no network call is made, and no calendar action or card is shown.

### Settings > Google Calendar (through Composio)

- **Use Google Calendar through Composio** (off by default).
- **Composio API key**: he pastes his own key. It is saved only in the macOS
  Keychain (`com.yapi.Yapi` / `composio-api-key`, this device only). It is
  never written to UserDefaults, the SwiftData store, backups or logs.
  "Remove key" deletes it.
- **Connect Google Calendar**: Yapi asks Composio for a Connect Link and opens
  it in his default browser. He signs in to Google on Composio's page; Yapi
  never sees his Google password or tokens. Yapi polls the connected account
  (up to 5 minutes) and shows "Google Calendar connected". **Disconnect**
  deletes that connected account at Composio (the key stays).
- **Calendar helper in the bar (AI)** (off by default): see below.
- **Show my Google events in Today** (off by default, needs a connection):
  read only, shown with the Mac Calendar events.

### What Yapi sends (Composio REST API v3.1)

Base `https://backend.composio.dev/api/v3.1`, header `x-api-key`.

| When | Call |
| --- | --- |
| Settings opened / launch (toggle on) | `GET /connected_accounts?user_ids=<local id>&toolkit_slugs=googlecalendar&statuses=ACTIVE` |
| Connect | `POST /tool_router/session` (`user_id`, `toolkits.enable=[googlecalendar]`, `manage_connections.enable=false`, `workbench.enable=false`, `instant=false`), then `POST /tool_router/session/{id}/link` with `toolkit=googlecalendar`, then `GET /connected_accounts/{id}` until `ACTIVE` |
| His click on Add | `POST /tool_router/session/{id}/execute`, `GOOGLECALENDAR_CREATE_EVENT` with `summary`, `start_datetime`, `timezone`, `event_duration_hour/minutes`, `calendar_id=primary`, `send_updates=none`, `create_meeting_room=false` (no guests, no Meet link, nobody is emailed) |
| Today, if "Show my Google events" is on | `GOOGLECALENDAR_EVENTS_LIST` for that day (`timeMin`/`timeMax`, `singleEvents`, `orderBy=startTime`) |
| Disconnect | `DELETE /connected_accounts/{id}` |

The Composio `user_id` is a random local id (`yapi-<uuid>`), not his email.
Yapi never edits or deletes calendar events. `GOOGLECALENDAR_FIND_FREE_SLOTS`
is not used yet.

### Privacy note

**When this is on, calendar data goes through Composio's servers.** The event
he confirms (title, time, length), and, if "Show my Google events in Today" is
on, that day's event titles and times, pass through Composio, and Composio
holds the Google OAuth grant. That is a different trust model from EventKit,
where nothing leaves the Mac because of Yapi. Composio's own terms and
retention apply. Turning the toggle off stops all calls; Disconnect removes
the connected account; Remove key deletes the key from the Keychain.

### The calendar helper ("AI add to calendar")

- On only when both toggles are on (Composio and Calendar helper).
- In the bar, an explicit request shows a confirmation card instead of saving
  a task: "add to calendar: meeting with Prem tomorrow 4pm for 30 min",
  "add dentist friday 10am to my calendar", "calendar: standup 9:30am",
  "schedule call with Riya tomorrow 5pm".
- An event-like task with a clock time ("meeting with Prem tomorrow 4pm")
  saves as a normal task on Return; a small "Add to Google Calendar..." link
  under the chips opens the same card.
- Right-click a task (List, Today) > "Add to Google Calendar..." opens the card
  prefilled from the task (only when the Composio toggle is on).
- Parsing is on this Mac: `EventProposalParser` (NSDataDetector + rules: "for
  30 min", "4 to 5pm", "until 5pm") and, when the on-device Apple model is on
  and available, it may improve the title and fill a time the text mentions.
  It never invents a time or people. No time said: the card says so and
  guesses the next hour (today) or 9 AM (later day). No length said: 30 min,
  marked as a guess.
- **Nothing is created without his click on "Add to Google Calendar".**
  Return in the bar only shows "Click Add to put it on your calendar."
  "Save as a task instead" saves it as a normal Yapi task. Esc or x closes.

### Needs Ashish

1. Settings > turn on "Use Google Calendar through Composio".
2. Paste his Composio API key (from his Composio dashboard), Save key.
3. Click Connect Google Calendar and finish Google sign-in in the browser.
4. Optionally turn on the Calendar helper and "Show my Google events in Today".

Not verified end to end yet (needs his key and sign-in): the live session,
link, create and list calls, and the exact shape of Composio's response for
`htmlLink` and `items` (the parser searches nested JSON defensively).

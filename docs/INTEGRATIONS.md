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
- Shown in Today as "From your Mac Calendar" (time, colour, title, calendar
  name), separate from Yapi tasks. No check boxes, no shame.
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
3. Direct Google OAuth only if (1) is impossible. Composio: no.

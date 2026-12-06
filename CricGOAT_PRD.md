# CricGOAT — Product Requirements Document

**Document version:** 2.0  
**Product name:** CricGOAT  
**Product type:** Real-time multiplayer cricket auction web application  
**Frontend:** React + TypeScript + Vite + React Compiler  
**Hosting / deployment:** Vercel  
**Backend:** Supabase (Auth, PostgreSQL, Realtime, Storage only where needed, and Supabase Cron for due-lot settlement where enabled)  
**Package manager:** npm  
**Primary audience:** Friends and cricket fans running private, live cricket auctions  
**Launch scope:** Multiplayer only  
**Document status:** Master implementation specification for Codex

---

## 0. Decisions that are locked for this release

Codex must treat these as product decisions, not suggestions.

| Decision | Required implementation |
|---|---|
| Exact brand spelling | **CricGOAT** (capital C, GOAT uppercase) everywhere in the product and metadata |
| Hosting | Deploy the Vite frontend to **Vercel** |
| Frontend | Keep the existing Vite project; use React and TypeScript |
| React Compiler | Keep it enabled and verify its Vite integration works with the installed versions |
| Backend | Supabase is the only application backend for v1 |
| Database changes | Use the connected Supabase integration when available, and keep every schema change in version-controlled SQL migrations |
| Authentication | Real sign-in is required to create or join a room; support Google OAuth and passwordless email sign-in |
| User data | Store only the identity and display information required to run the game; do not request phone number, address, date of birth, or unrelated profile data |
| Auction mode | **Multiplayer only** for v1 |
| Solo vs AI | Show a visually clear **Coming Soon** card only; it must not create a room, navigate to a fake route, or run partial AI logic |
| Auction formats | Mega Auction, Mini Auction, and Legends Auction |
| Rooms | Private-by-default rooms, unique room IDs/codes, shareable join links, authenticated membership |
| Live auction | Bids, timers, sale settlement, purse, squads and auction events must be server/database-authoritative |
| Real-time transport | Supabase Realtime private Broadcast channels; Presence is for online indicators only |
| Deploy model | Vercel hosts the static frontend; Supabase provides auth, database, realtime and scheduled settlement. Do not add Firebase, Cloudflare, a custom socket server, or a second backend |

**Product promise:** Create a room. Invite your friends. Pick your franchise. Build your squad live.

CricGOAT is a fan-made cricket auction game. It is not an official IPL, BCCI, team, player, or league product. Do not imply official affiliation.

## 1. Product vision

CricGOAT is a polished, reliable multiplayer cricket auction platform where authenticated users create or join a private room using a room code, claim a franchise, and compete in a synchronized live auction. The experience should feel like a premium sports broadcast and a professional auction control room, while remaining easy enough for a first-time user to understand without reading a long manual.

The core value is not a large collection of unrelated features. The core value is a smooth, fair and exciting live auction that works consistently for every participant. Every manager in a room must see the same player, current bid, leading franchise, timer, sold/unsold state, purse and squad state. Refreshing a page, briefly losing a network connection, or joining from another device must not corrupt the auction.

### 1.1 Product principles

1. **Fairness before animation:** the database decides which bid wins; the interface communicates the result.
2. **Realtime, not refresh-based:** users receive committed state changes without manually refreshing.
3. **Minimal user information:** authentication and a display name are enough to play.
4. **Private by default:** a room is accessible only to authenticated members who have its valid code/invitation and pass membership checks.
5. **One source of truth:** PostgreSQL owns the auction state. The browser never owns the official timer, purse or winner.
6. **Fast and calm UX:** do not block the interface with unnecessary requests, rerenders, animations, forms or personal-data collection.
7. **Build in tested stages:** finish and test each phase before moving to the next.

## 2. Reference product and intended differentiation

Use these sources as a feature reference, not as code or visual templates to copy:

- Live reference: https://crickauction.in/
- Public reference repository: https://github.com/Shaurya01836/crickauction
- Reference README: https://github.com/Shaurya01836/crickauction/blob/main/README.md
- Reference theme notes: https://github.com/Shaurya01836/crickauction/blob/main/THEME.md

The reference establishes a baseline for private multiplayer rooms, franchise selection, live bidding, auction formats, player sets, countdown extensions, squad/purse constraints, auction summaries and related cricket-auction flows. Its current repository documentation describes a different infrastructure stack. CricGOAT must implement its own original code and interface using the stack specified in this PRD.

**Do not copy the reference source code, branding, page layout, artwork, team marks, player photographs or proprietary assets.** Reproduce the useful product behaviours through an original implementation. Use assets only when the project has permission to use them. Where licensed artwork is unavailable, use clean initials/monograms and original abstract cricket graphics.

## 3. Goals, non-goals and release boundaries

### 3.1 V1 goals

- Let a user sign in with as little friction and personal information as possible.
- Let a host create a private auction room and receive a unique room code and shareable link.
- Let authenticated friends join using the code or link.
- Let each participant claim one available franchise, with no duplicate ownership.
- Let the host configure and start Mega, Mini or Legends auctions.
- Provide a synchronized, real-time auction console with reliable bidding and countdowns.
- Enforce purse, bid increments, squad limits, overseas-player limits, and player uniqueness in the database.
- Recover cleanly after disconnects, refreshes, duplicate clicks and concurrent bids.
- Show completed squads, spending, unsold players and a final auction summary.
- Deploy from the existing Vite project to Vercel and connect to Supabase.

### 3.2 Explicitly out of scope for v1

- Solo vs AI gameplay. Show **Coming Soon** only.
- AI squad ratings, LLM scout reports or AI-generated bidding.
- Player trading between franchises.
- Real-money purchases, payments, gambling, cash prizes or betting.
- Public matchmaking, open room discovery or public spectator rooms.
- Spectator-only accounts. V1 rooms contain authenticated managers and the host; the host can also be a manager.
- Voice chat, video chat, streaming or live commentary.
- Native mobile apps. The first deliverable is a responsive website.
- Fantasy cricket, live match scores, fantasy points or streaming matches.
- Automatic import from unofficial scraping sources.
- A fully featured public social network, followers, DMs or public user profiles.

Do not quietly add out-of-scope features because they appear in the reference repository. Put future ideas in a clearly labelled backlog instead of shipping incomplete controls.

## 4. User roles and permissions

### 4.1 Roles

- **Visitor:** can view the landing page, public help/rules and sign-in screen. Cannot view room contents or join an auction without authentication.
- **Authenticated user:** can create rooms, join a room with a valid code, claim an available franchise, bid for that franchise and view their own room history.
- **Room host:** creator of a room. Has room settings, participant management, start/pause/resume, skip/re-auction and end-auction controls. The host may also claim a franchise and bid as its manager.
- **Franchise manager:** a room member who owns one selected franchise in that room and may bid only for that franchise.
- **Platform admin:** a separately authorized operator who may manage global player/team data and moderate the platform. Admin privileges must be checked server-side; never infer them from a hidden client-side button or editable user metadata.

### 4.2 V1 permission matrix

| Action | Visitor | Authenticated user / manager | Host | Platform admin |
|---|---:|---:|---:|---:|
| View landing/help | Yes | Yes | Yes | Yes |
| Create room | No | Yes | Yes | Yes |
| Join room by valid code | No | Yes | Yes | Yes |
| Claim an available team | No | Yes | Yes | Audited override only |
| Place bid for owned team | No | Yes | If host owns a team | Audited override only |
| View a room | No | Room members only | Yes | Support-only access, audited |
| Change room settings while waiting | No | No | Yes | Audited override |
| Start/pause/resume auction | No | No | Yes | Audited override |
| Remove a participant | No | No | Yes | Audited override |
| Re-auction an unsold player | No | No | Yes | Audited override |
| Edit global player/team dataset | No | No | No | Yes |

A user may own at most one franchise per room in v1. A franchise may have at most one manager. The host role and manager role are separate permissions, so the host can also manage one franchise.

## 5. Core user journeys

### 5.1 First-time user

1. Opens CricGOAT.
2. Sees the product promise and two primary actions: **Create Auction** and **Join Room**.
3. Chooses an authentication method: Google or email magic link/OTP.
4. Completes sign-in.
5. If no usable display name exists, enters a display name. No other profile form is required.
6. Lands on the dashboard.

### 5.2 Host creates a room

1. Selects **Create Auction**.
2. Selects Mega, Mini or Legends.
3. Enters a room name.
4. Selects participating franchises (2–10 by default; host-configurable within safe limits).
5. Chooses a player pool for the selected format.
6. Configures purse, squad limits, overseas limit, bid increments and timer settings using sensible defaults.
7. Reviews the setup and creates the room.
8. Backend creates a UUID room record and a separate unique human-readable room code.
9. Host lands in the waiting lobby and can copy the room code or invite URL.
10. Host may claim a franchise and wait for other users.

### 5.3 Participant joins

1. Signs in.
2. Enters the room code or opens an invite URL.
3. Backend validates the room, status, code, capacity and user membership.
4. User sees the lobby with available franchises only.
5. User claims one available franchise.
6. Lobby updates in real time for everyone.
7. User remains assigned to that franchise after refresh or temporary disconnect.

### 5.4 Host starts the auction

1. Host confirms the configured team slots and participant readiness.
2. Host reviews the final rules summary.
3. Host presses **Start Auction** and confirms.
4. Backend validates all start conditions, freezes a settings snapshot, generates/stores the player order and opens the first lot atomically.
5. Every connected participant receives the same authoritative auction snapshot/event.

### 5.5 Managers bid in real time

1. Current player and base price appear for all members.
2. The database-backed countdown runs from the authoritative deadline.
3. A manager clicks **Bid** or a valid quick-bid option.
4. The UI immediately shows the request as pending, not accepted.
5. A database function locks the relevant live lot and validates the bid, team, amount, deadline and constraints.
6. If accepted, the database records the bid and increments the room state version in the same transaction.
7. Realtime broadcasts the committed bid to all members.
8. If rejected, the client shows a brief, specific reason and reconciles with the latest room state.
9. When the deadline expires, the server settles the lot once as SOLD or UNSOLD and progresses the auction.

### 5.6 User reconnects

1. Client reconnects to the private room channel.
2. Client re-authenticates and revalidates membership.
3. Client fetches the authoritative room snapshot.
4. Client applies only events newer than the snapshot's `state_version`.
5. The user's team assignment, bid history, purse and squad remain intact.
6. Duplicate or late clicks from the old connection cannot mutate a newer lot.

## 6. Authentication and minimal user data

### 6.1 Authentication methods

- Google OAuth through Supabase Auth.
- Email passwordless sign-in using magic link or OTP.
- Do not implement a custom password store.
- No anonymous/guest user mode in v1. A signed-in identity is required to create/join rooms and own a team.

### 6.2 Required user data only

Store:

- Supabase Auth user ID.
- Email in Supabase Auth only, for authentication and account recovery.
- Display name (required for lobby and bidding identity).
- Avatar URL (optional; may use the OAuth provider's image if available).
- Created/updated timestamps.

Do **not** request or store phone number, home address, date of birth, gender, contacts, precise location, or unrelated personal details. Do not expose email addresses to other room members. Other users see the display name and optional avatar only.

### 6.3 Profile handling

- Create a minimal `profiles` row from an auth trigger or a safe first-login upsert.
- Let the user update their display name and avatar only.
- Validate display name length and escape/render it safely.
- If a user changes their display name during an active auction, update the profile but do not rewrite historical bid records. The bid event keeps the display name snapshot used when the bid was accepted.
- Provide sign-out and an account-deletion request path. Explain that completed auction records may retain anonymized manager labels for room integrity where required; do not retain unnecessary personal data.

## 7. Product information architecture and routes

Use React Router (or an equivalent already installed in the project). Every route must support direct loading/refresh on Vercel.

| Route | Purpose | Access |
|---|---|---|
| `/` | Landing page | Public |
| `/auth` | Google/email sign-in | Public |
| `/dashboard` | Create/join actions and the user's active/recent rooms | Authenticated |
| `/create` | Auction creation wizard | Authenticated |
| `/join` | Enter room code | Authenticated |
| `/room/:roomCode` | Waiting lobby | Authenticated room member |
| `/auction/:roomCode` | Live auction console | Authenticated room member |
| `/auction/:roomCode/results` | Final squads and auction summary | Authenticated room member |
| `/profile` | Minimal profile settings and personal room history | Authenticated |
| `/guide` | How to create, join and bid | Public |
| `/privacy` | Privacy policy | Public |
| `/terms` | Terms and fan-made disclaimer | Public |
| `*` | Designed 404 page | Public |

No active `/solo` route in v1. The **Solo vs AI — Coming Soon** card must not link to a fake page.

## 8. Auction formats

All three formats must use one shared auction engine and a mode-specific rules/player-pool configuration. Do not build three separate bidding systems.

### 8.1 Mega Auction

- Starts with fresh squads unless host-configured opening retentions are explicitly enabled.
- Uses the full selected Mega player pool.
- Players are arranged into configurable sets/categories such as marquee, batters, wicketkeepers, all-rounders, pace bowlers, spinners and uncapped players.
- Each player has a base/reserve price, role, country, category and optional stats.
- Player order is generated once at auction start, persisted, and shared by every member.
- Unsold players may be placed into a host-triggered or configured re-auction round.

### 8.2 Mini Auction

- Includes a pre-auction retention/release phase.
- Host chooses a mini-auction player pool and configures how many players may be retained, the retention price/deduction rules and whether RTM is enabled.
- Each manager submits retention choices for their own franchise before the auction starts.
- Host can review and lock the retention phase.
- Retained players and their deductions are stored before live bidding begins.
- Released players join the auction pool exactly once.
- The retained squad and remaining purse are visible to the relevant manager and room members according to the room display settings.
- Do not hardcode one real-world season's retention list, purse, RTM count or auction pool as permanent truth. Season datasets must be versioned and editable by an authorized admin.
- If a particular RTM rule cannot be implemented and tested in the first Mini release, it must be disabled in the setup UI and clearly labelled as a future enhancement. Never display a working RTM toggle that has no backend implementation.

### 8.3 Legends Auction

- Uses a separate Legends player pool.
- Player records may include era, country, role and short career highlights where verified data is available.
- Uses the same bidding engine, team purse logic, timer, squad constraints and final summary as Mega.
- Host can configure team count, purse, bid increments, squad limits and timer settings.
- Never mix Legends players into the Mega pool unless a future explicit custom pool is created.

### 8.4 Player pool/data requirements

- Player records must be managed as structured database rows, not embedded as huge frontend arrays.
- Every player needs a stable ID, display name, country, role, base price, format/pool membership and active state.
- Optional fields: image path, date of birth/age if legitimately sourced, batting style, bowling style, stats JSON and short bio.
- Store player-data source and last-reviewed date for imported data.
- Provide a CSV import template for authorized admins. Validate duplicates, required fields, numeric prices, roles, countries and pool membership before commit.
- Do not scrape player images or team logos. Use permitted assets or initials/placeholders.
- The app must remain usable even when a player image is missing or fails to load.

## 9. Room creation, room IDs and lobby

### 9.1 Room code design

- Each room has an internal UUID primary key and a separate human-readable `room_code`.
- Visible code format: `CG-XXXXXXXXXX` (example only; do not hardcode it). Use a cryptographically strong random generator and an alphabet that avoids ambiguous characters where practical.
- Enforce a unique database constraint on normalized `room_code`; retry creation on collision.
- Room code matching is case-insensitive and ignores accidental spaces/hyphens in user input after normalization.
- Room code is an invite identifier, not an authorization bypass. Joining still requires Supabase authentication, membership validation, rate limiting and room capacity checks.
- The shareable URL should be of the form `/join?code=...` and must not contain a Supabase secret or database credential.
- A room is private by default. No public room directory in v1.
- If a host revokes/regenerates a code, old codes must stop working. Only waiting rooms may regenerate codes; active rooms cannot silently invalidate current members.

### 9.2 Room configuration defaults

Defaults are product presets, not official league rules. Host can change them before the auction starts.

| Setting | Suggested default | Constraint |
|---|---:|---|
| Teams | 10 | Minimum 2; maximum 10 in v1 |
| Initial purse | 120 crore | Host configurable |
| Maximum squad size | 25 | Host configurable; must be greater than zero |
| Minimum squad size | 18 | Host configurable and cannot exceed maximum |
| Maximum overseas players | 8 | Host configurable; cannot exceed squad maximum |
| Lot timer | 20 seconds | Host configurable within safe bounds |
| Late-bid threshold | 3 seconds | Must be less than lot timer |
| Late-bid extension | 5 seconds | Host configurable within safe bounds |
| Maximum total extension | 30 seconds | Prevent endless timer extension |
| Re-auction | Enabled | Host can disable before start |
| Currency display | INR | Display in lakh/crore notation |

Do not claim these are the official current IPL rules. They are editable game defaults.

### 9.3 Lobby requirements

- Show room name, normalized room code, auction type, room status, host display name, configured franchises, claimed franchises and ready state.
- Show each participant's display name, optional avatar, online/disconnected state, claimed team and readiness.
- User can claim only an available franchise. A successful team claim is committed through a database function.
- Prevent duplicate team claims with database uniqueness/transaction checks, not just disabled buttons.
- Host can lock/unlock the lobby, remove a member, cancel a waiting room and start when validation passes.
- A kicked user cannot rejoin the same room unless the host explicitly unbans them.
- A disconnected manager retains the franchise. Presence is informational and does not erase membership or release a team.
- Host can copy room code and invite link. Provide a clear copied state.
- V1 lobby chat is optional and not launch-blocking. Do not let a chat feature delay the auction engine; if added, it must use room membership RLS, bounded message length and rate limits.

### 9.4 Start conditions

The database start function must reject the start request unless:

- Caller is the room host.
- Room is in `waiting` state and not cancelled.
- At least two franchises are configured and claimed by distinct authenticated managers.
- Every selected franchise has exactly one manager in v1.
- Player pool contains at least one eligible player and no duplicate player IDs.
- Every selected player has a valid base price, role and country.
- Purse, bid rules, squad limits and timer settings pass server-side validation.
- Mini retention phase is complete and locked when the format is Mini.
- No start operation is already processing.

The start command must be idempotent. Repeated clicks must not create multiple player orders or multiple current lots.

## 10. Real-time multiplayer auction console

The live auction console is the highest-priority screen in the application. It must be polished, fast, readable and usable on desktop, tablet and mobile.

### 10.1 Player spotlight

Display:

- Player name and optional player image/placeholder.
- Role, country and overseas indicator.
- Category/set and capped/uncapped tag where applicable.
- Base price.
- Current lot number and total players in the order.
- Optional verified career stats; hide unavailable fields instead of inventing values.
- Clear lot status: UP FOR BID, SOLD, UNSOLD, PAUSED or FINALIZING.

### 10.2 Bid panel

Display:

- Current highest bid in large type.
- Leading franchise name/initials and manager display name.
- Next valid bid amount.
- Main **BID** action with the amount visible on the button.
- Optional quick-bid choices for valid increments.
- Pending state while the server validates the request.
- Accepted/rejected feedback with clear reason.

Rules:

- Never show “Bid placed” as confirmed until the database function succeeds.
- Disable bidding for non-members, non-managers, disconnected clients, users without an assigned team, already-leading team (unless the product explicitly supports self-raising, which v1 should not), paused/completed rooms, expired lots, insufficient purse or violated roster constraints.
- A rejected bid must not alter current bid, purse, squad or timer.
- Avoid accidental double-clicks. Each UI submission includes a unique `client_request_id`; the database is idempotent for that request.
- Network latency should produce a small pending indicator, not freeze the whole screen.

### 10.3 Countdown and timer

- The authoritative deadline is `ends_at` in PostgreSQL (`timestamptz`).
- The browser displays `max(0, ends_at - estimated_server_now)` and never writes the official deadline directly.
- On connection, get server time from a trusted RPC/snapshot response and estimate clock offset. Recalibrate after reconnect and periodically during a long room session.
- Use one isolated countdown component. Tick the display at approximately 4–10 updates per second only while visible; do not trigger a full application re-render for each tick.
- Do not broadcast one event per second. Broadcast only meaningful state transitions and accepted commands.
- On late bid, the database extends the deadline according to the stored rule and maximum-extension cap.
- At zero, show `FINALIZING` until the server confirms SOLD/UNSOLD. Do not locally declare the winner.
- Respect reduced-motion settings; the timer must remain clear without animation.

### 10.4 Franchise scoreboard

For each participating franchise show:

- Team short name/identity.
- Manager display name and online indicator.
- Remaining purse and spent amount.
- Squad count versus configured maximum.
- Overseas count versus configured maximum.
- Current status, such as highest bidder or no bid.

The current user's franchise should be visually highlighted without hiding other teams. On mobile, present teams in a horizontal scroll strip or collapsible drawer. Never make users pan the entire page horizontally.

### 10.5 Bid history and auction feed

- Show accepted bids in descending or chronological order with manager, franchise, amount and time.
- Show SOLD/UNSOLD outcomes and player identity.
- Only display committed, server-confirmed events.
- Use bounded pagination/windowing for long event lists; do not load an unbounded history into the live view.
- Host controls must be separated from regular manager controls.

### 10.6 Host controls

Available to the room host:

- Pause auction.
- Resume auction.
- Mark a current lot unsold with confirmation where allowed.
- Re-auction an unsold player if enabled.
- Skip/withdraw a queued lot only if rules permit; record an audit event.
- End auction with a strong confirmation step.
- Remove or ban a participant.

No host action may silently change an accepted bid. Manual overrides must be written to an immutable audit/event record with actor, action, timestamp and reason.

### 10.7 Results screen

When completed, display:

- Final squad for each franchise.
- Players won and winning prices.
- Total spent and purse remaining.
- Indian/overseas count or configured local/overseas count.
- Role distribution and simple squad composition summary.
- Sold and unsold player lists.
- Auction settings snapshot and completion time.
- A link back to the room results for members.

V1 does not need AI ratings, trades, social posters or public profile stats. These are future backlog items.

## 11. Auction rules and financial correctness

All authoritative rules must run in PostgreSQL functions/transactions. Client-side validation is only for immediate visual feedback.

### 11.1 Money representation

- Use integer arithmetic only for prices and purse.
- Since the initial product is an IPL-style auction displayed in INR lakh/crore, store values in **integer lakh units** (for example, ₹2.50 crore = 250 lakh). Define the unit clearly in column names, API types and helper names.
- Never use JavaScript floating-point arithmetic for authoritative bid/purse calculations.
- Format amounts only at the UI boundary (for example, `₹2.50 Cr` or `₹75 L`).
- Reject negative, zero where not permitted, out-of-range, NaN, Infinity, fractional lakh and malformed bid values.

### 11.2 Minimum bid and increments

- Base price is the opening bid.
- Subsequent minimum bid is determined by a stored, ordered increment table/JSON rule snapshot.
- The database calculates the minimum acceptable next bid. It never trusts a client-supplied “next bid” calculation.
- A manual bid must be greater than or equal to the server-computed minimum and conform to the configured increment policy.
- The UI always displays the next valid amount using the same server-provided rule snapshot.

### 11.3 Purse / squad feasibility

- A team cannot bid above its available purse.
- If a minimum squad size is configured, a team cannot spend so much that it becomes mathematically impossible to fill the remaining required slots at the configured minimum acquisition price. Enforce this affordability reserve on the database side.
- A team cannot acquire more than the maximum squad size.
- A team cannot exceed the maximum overseas-player count.
- The same player cannot be acquired by two teams or sold twice in one auction.
- A player already retained in a Mini auction cannot re-enter the live pool unless explicitly released.
- The team purse is deducted only once when the lot is settled SOLD, not when a bid is merely leading.
- On outbid, no purse deduction occurs.

### 11.4 Late bids

- If a valid bid arrives inside the configured late-bid threshold, extend `ends_at` by the configured extension.
- Cap the resulting deadline at the lot's `max_ends_at` or other fixed maximum-extension rule.
- Use PostgreSQL time, never the browser clock, to decide whether a bid is late.
- A bid arriving exactly at/after deadline is rejected, even if the client still displays a small positive number due to clock/render latency.

### 11.5 Atomic bid transaction

Implement one authoritative database function such as `place_bid(room_id, lot_id, team_id, amount_lakh, client_request_id)`.

Inside one transaction it must:

1. Resolve caller identity using `auth.uid()`.
2. Verify the caller is an active member and manager of the supplied team in this room.
3. Lock the room/current-lot row using an appropriate row-level lock (`SELECT ... FOR UPDATE`) to serialize competing bids for the same lot.
4. Confirm room and lot are in active/bidding state.
5. Confirm the submitted lot ID still matches the current lot. A stale click for an old lot must never apply to the next lot.
6. Check the PostgreSQL deadline using server time.
7. Check client request idempotency.
8. Calculate the minimum next bid and validate the amount/increment.
9. Validate purse, affordability reserve, duplicate ownership and squad/overseas limits.
10. Insert the accepted bid record.
11. Update the lot's current amount/high bidder/deadline.
12. Increment the room `state_version` and append an immutable auction event.
13. Return an explicit success result and the new authoritative state/version.

If any check fails, roll back without partial updates and return a structured error code/message. Simultaneous requests must serialize so only a valid next bid can win. The same `client_request_id` retried by the same user must return the original result or a deterministic duplicate response, not create a second bid.

### 11.6 Sale settlement

Implement an idempotent database function such as `settle_expired_lots()` / `settle_lot(room_id, lot_id)`.

For an expired lot it must:

- Lock the lot and room in a consistent lock order.
- Return safely if the lot has already been settled.
- If there is a valid high bidder, revalidate team and constraints, insert exactly one squad ownership row, deduct purse exactly once, and mark SOLD with winner and final price.
- If there is no valid high bidder, mark UNSOLD.
- Append a sale/unsold event and increment room state version.
- Advance to the next eligible queued lot, or mark the auction completed when none remain.
- Clear or update current-lot fields atomically.

The sale, squad insertion, purse deduction, lot status, event insertion and progression must be in the same database transaction. Use unique constraints to prevent duplicate player ownership and duplicate settlement.

### 11.7 Auction lifecycle state machine

Room states:

`waiting -> active <-> paused -> completed`

`waiting -> cancelled`

Lot states:

`queued -> live -> sold | unsold | skipped`

A settled unsold lot can enter `queued` again only through a host-authorized re-auction operation that creates a new lot attempt/history record or increments an explicit attempt number. Never overwrite the historical result of the earlier attempt.

All transitions must validate the previous state, expected actor and current version. Use conditional updates and database locks to prevent invalid transitions.

## 12. Supabase architecture

Supabase is the application backend. Vercel is the frontend hosting/deployment platform. No custom long-running server is required for the core v1 architecture.

### 12.1 Responsibilities

| Component | Responsibility |
|---|---|
| Supabase Auth | Google OAuth, email OTP/magic links, session management |
| Supabase PostgreSQL | Rooms, memberships, franchises, players, player pools, bids, lots, squads, events, constraints and authoritative transactions |
| Supabase Realtime | Private room broadcasts and presence/online indicators |
| Supabase Storage | Optional permitted player/avatar/team assets; do not require it for a working MVP |
| Supabase Cron | Periodically invoke indexed, idempotent settlement for expired active lots, where available |
| Vercel | Build/deploy static Vite assets, HTTPS, domain and preview/production environments |

Do not use Vercel Functions as a permanent WebSocket server. Do not use client-to-client peer messaging for authoritative bids. Realtime is provided by Supabase.

### 12.2 Realtime pattern

Use private room-scoped Broadcast channels, for example `room:<room_uuid>`.

- Disable public Realtime channel access for the production project where compatible with the deployed channel design.
- Require a valid authenticated Supabase JWT.
- Add `realtime.messages` RLS policies that permit room members to subscribe to their room's private channel. A user who is not a member must not receive messages even if they know the room UUID/code.
- Prefer database-triggered Broadcast for committed auction state changes. Supabase documents Broadcast as the recommended option for scalable and secure database change delivery; do not broadcast speculative client state.
- Use Presence for online indicators only. Presence must never determine ownership, host rights, bid validity or auction progression.
- Use compact event payloads; never broadcast email, auth tokens, secrets or unnecessary personal data.
- Do not broadcast a timer tick every second. Broadcast accepted bids, state transitions, new lot, pause/resume, sold/unsold and membership changes.

### 12.3 Snapshot and event ordering

To avoid gaps or stale state during initial subscription and reconnection:

1. Authenticate and subscribe to the private room channel.
2. Wait for the channel's subscribed/authorized status.
3. Buffer incoming events temporarily.
4. Call `get_room_snapshot(room_code or room_id)` to fetch a consistent snapshot plus `state_version` and server time.
5. Render the snapshot.
6. Apply only buffered/new events whose version is greater than the snapshot version, in version order.
7. Ignore duplicate events at or below the latest applied version.
8. On a version gap, reconnect or request a fresh snapshot.

Every committed room event has a monotonically increasing `state_version`, unique event ID, event type, room ID, occurred-at timestamp and minimal payload. Reconnect always reconciles from PostgreSQL. Realtime is a delivery mechanism, not the database of record.

### 12.4 Automatic deadline settlement

A live auction must not depend on the host's browser remaining open to decide a sale.

- Implement an indexed, idempotent database routine to find and settle expired live lots.
- Where the connected Supabase project and plan support it, configure Supabase Cron to run the due-lot processor at a short interval (target: once per second; use the documented supported scheduling interval and keep the function indexed and bounded).
- The routine must process only due lots, use `FOR UPDATE SKIP LOCKED` or equivalent concurrency protection, and process a bounded batch per execution.
- Do not scan every completed room or every player on each run. Add a partial index over active live lots and deadlines.
- If sub-minute Cron is unavailable on the chosen Supabase plan, provide a safe recovery fallback: clients may request `settle_expired_lots` after observing expiry and on reconnect; the database function remains authoritative and idempotent. Clearly document this limitation and do not claim unattended one-second settlement until the scheduler is configured and tested.
- The countdown visual is driven by the authoritative deadline, not the Cron interval. Cron only performs settlement/progression.

### 12.5 Vercel and Supabase environment variables

Frontend variables:

```env
VITE_SUPABASE_URL=https://YOUR_PROJECT_REF.supabase.co
VITE_SUPABASE_PUBLISHABLE_KEY=YOUR_SUPABASE_PUBLISHABLE_KEY
```

Use the currently recommended Supabase publishable key format if the project provides one. A legacy anon key may be used only if that is what the connected project exposes and it is safe under RLS.

Never put any of the following in a `VITE_` variable or browser bundle:

- Supabase secret key / service-role key.
- Database password or direct Postgres connection string.
- OAuth client secret.
- Cron authorization secret.
- Any private API key.

Vite variables prefixed with `VITE_` are public and bundled into client code. Keep privileged secrets only in Supabase Vault or a secure server-side environment when truly needed.

## 13. Recommended database model

Codex must inspect the connected Supabase project before creating tables. If the project is new/empty, create the schema below through migrations. If it already contains tables, inspect and safely reconcile; never drop or overwrite existing user data to force the PRD schema.

Suggested core tables (names may be adapted consistently):

| Table | Purpose | Important fields / constraints |
|---|---|---|
| `profiles` | Minimal display profile | `id` references `auth.users`, `display_name`, nullable `avatar_url`, timestamps |
| `franchises` | Global franchise catalogue | `id`, `name`, `short_name`, optional permitted asset path, active flag |
| `players` | Canonical player catalogue | `id`, name, country, role, base price in lakh, active flag, optional stats/image/source metadata |
| `player_pools` | Mega/Mini/Legends dataset versions | `id`, `format`, `name`, `season_label`, `source`, `reviewed_at`, status |
| `player_pool_players` | Players included in a pool | `pool_id`, `player_id`, set/category, order hints; unique `(pool_id, player_id)` |
| `rooms` | Auction room and frozen configuration | UUID `id`, unique normalized `room_code`, `host_user_id`, name, format, status, settings snapshot, `state_version`, `current_lot_id`, timestamps |
| `room_members` | Room membership and roles | `room_id`, `user_id`, role, claimed team reference, membership status, joined time; unique `(room_id, user_id)` |
| `room_teams` | Franchise instance/purse in one room | `id`, `room_id`, franchise reference/snapshot, manager user, initial/remaining purse in lakh, spent, squad and overseas counts; unique room+franchise and room+manager where appropriate |
| `auction_lots` | Individual player attempts in an auction | `id`, `room_id`, `player_id`, sequence, attempt, status, base/current bid, high bidder/team, `ends_at`, `max_ends_at`, winner/final price |
| `auction_bids` | Append-only accepted bid history | `id`, `room_id`, `lot_id`, `user_id`, `team_id`, amount in lakh, `client_request_id`, accepted time; unique idempotency key |
| `team_squad_players` | Players acquired/retained by a room team | `room_id`, `room_team_id`, `player_id`, price in lakh, source (`auction`/`retained`), acquisition time; unique `(room_id, player_id)` |
| `auction_events` | Immutable audit/event stream | event ID, room ID, `state_version`, actor, event type, minimal JSON payload, timestamp; unique `(room_id, state_version)` |
| `room_join_attempts` | Join rate limiting/audit | user ID, room code hash/normalized identifier, attempt time, result; retain only what is needed for rate limits/security |
| `room_bans` | Kicked/blocked members | room ID, user ID, actor, reason, timestamp; unique room+user |
| `mini_retention_selections` | Mini pre-auction decisions | room ID, team ID, player ID, retention status/price, submitter, lock state |

### 13.1 Database requirements

- Use UUID primary keys for internal entity IDs.
- Use foreign keys, `NOT NULL`, `CHECK`, `UNIQUE` and partial indexes to protect invariants.
- Use integer price units (`price_lakh`) and integer purse units; no floating-point database type for auction currency.
- Use `timestamptz` for all server timestamps.
- Store the rules/settings snapshot on each room before start. Do not let later changes to global defaults mutate active rooms.
- Store accepted bid history append-only. Do not update old bid amounts to represent a new bid.
- Store state version on each room and event sequence on every room mutation.
- Store the final result snapshot when an auction completes so results remain readable even if the global player catalogue is later edited.
- Include indexes for room membership, room code, active status, current lot/deadline, lot sequence, bid history and squad membership.
- Use a partial index for active lots, for example only rows whose status is `live`.
- Avoid unbounded JSON blobs for core relational facts such as purse, team ownership or winning bid. JSONB is appropriate for frozen settings and optional metadata, not for fields that require transactional constraints.

### 13.2 Required database functions / RPCs

Names may change, but each operation must be implemented with equivalent checks and tests.

- `create_room(...)`
- `join_room(room_code)`
- `leave_room(room_id)`
- `claim_franchise(room_id, franchise_id)`
- `release_franchise(room_id)` (waiting state only)
- `set_ready(room_id, ready)`
- `get_room_snapshot(room_code or room_id)`
- `update_room_settings(room_id, settings)` (host; waiting state only)
- `start_auction(room_id)` (host; idempotent)
- `submit_mini_retention_choices(room_id, choices)`
- `lock_mini_retention_phase(room_id)` (host)
- `place_bid(room_id, lot_id, team_id, amount_lakh, client_request_id)`
- `pause_auction(room_id)` / `resume_auction(room_id)`
- `settle_expired_lots()` / `settle_lot(room_id, lot_id)`
- `mark_lot_unsold(room_id, lot_id)` (host, audited)
- `reauction_lot(room_id, lot_id)` (host, if enabled)
- `end_auction(room_id)` (host, audited)
- `remove_room_member(room_id, user_id)` / `ban_room_member(room_id, user_id)`

### 13.3 Security-definer function rules

- Put internal helper functions in a non-exposed schema (for example `private`) wherever practical.
- Any RPC entry point called by the browser through `supabase.rpc()` must live in a schema exposed through the Supabase Data API (normally `public`) and must have explicit grants. If a custom API schema is used, document and configure it deliberately. Do not put a client-callable RPC only in an unexposed schema and then leave the frontend unable to call it.
- Use `SECURITY DEFINER` only where elevated access is genuinely required.
- Set a safe, empty/pinned `search_path` and fully qualify table/function names in every security-definer function.
- Resolve the acting user with `auth.uid()` and perform explicit role/membership checks inside the function. A public RPC wrapper must not be able to bypass those checks.
- Revoke execute from `public`/`anon` by default and grant only to intended roles.
- Validate all inputs and never trust a supplied `user_id` when the caller identity is available through the JWT.
- Be covered by authorized and unauthorized test cases.

Do not expose service-role access to the browser. RLS must remain enabled on every exposed table.

## 14. Row Level Security and privacy rules

Enable RLS on all tables exposed through the Supabase Data API. Create a separate policy for each required operation and role. Grant only the minimum table privileges required.

Required access model:

- `profiles`: user can read/update their own profile; other room members can see only safe display fields through an approved view/RPC.
- `rooms`: only members can read private room details. A room code lookup function returns only the safe fields needed for a join attempt before membership is granted.
- `room_members`: users can see members in their own rooms; only safe membership columns should be exposed.
- `room_teams`: members of the room can read room team purse/squad summaries; only safe RPCs can claim/change manager ownership.
- `players`, `franchises`, `player_pools`, `player_pool_players`: authenticated users can read active pool data; only platform admins can modify global data.
- `auction_lots`, `auction_bids`, `team_squad_players`, `auction_events`: room members can read records for their rooms; clients cannot directly insert/update/delete authoritative auction records.
- `room_bans` and join-attempt records: visible only to authorized host/admin functions, not regular room members.
- Realtime private-channel policies: only current room members may subscribe to or receive broadcasts for that room topic.

Use database functions for writes to auction-critical tables. Do not grant authenticated users direct `UPDATE` access to purse, current bid, winning bidder, room state, lot status, or squad ownership.

Do not use mutable `user_metadata` as the source of admin authorization. Store platform-admin authorization in a protected database table or trusted app metadata controlled only by server/admin tooling.

## 15. Design system and visual direction

### 15.1 Brand

- Name: **CricGOAT**.
- Suggested tagline: **Own the Bid. Build the Greatest XI.**
- Tone: confident, competitive, premium, cricket-first and modern.
- Logo direction: original goat-inspired cricket mark or monogram that combines a cricket ball/seam, wicket or shield. Avoid reproducing official league/team emblems.

### 15.2 Visual language

Build an original premium sports-auction identity. It may use a dark stadium atmosphere, but must not imitate the reference website's exact monochrome pixel/glass theme.

Suggested tokens:

- Base background: deep midnight/charcoal (`#080D12` / similar).
- Main surfaces: layered graphite (`#111A21`, `#17232B`).
- Primary accent: vivid pitch-lime / electric green (`#B9F34A` or a close accessible variant).
- Secondary accent: warm championship gold for awards/important auction moments.
- Main text: near-white.
- Secondary text: cool slate.
- Success/SOLD: accessible green.
- Warning/FINALIZING: amber.
- Error/UNSOLD or rejected action: red used sparingly and with text labels.

Keep contrast high. Do not use excessive neon glows, excessive gradients, cluttered glass panels, tiny labels or distracting full-screen animations.

### 15.3 Typography and layout

- Use a strong modern display face for hero/section headings and a highly readable sans-serif for interface text and numeric values.
- Use tabular numerals for timers, current bids and purse amounts so values do not visually jump.
- Use consistent spacing, radii, border weights and elevation tokens.
- Desktop auction console: player spotlight and bidding stage in the central/left area; team scoreboard and event feed in supporting columns.
- Tablet: collapse supporting panels into drawers/tabs while keeping current bid and bid button visible.
- Mobile: stack player, bid panel and team strip; make the bid button sticky/accessible near the bottom; never force page-wide horizontal scrolling.
- Minimum interactive target size: 44x44 CSS pixels where practical.

### 15.4 Motion and sound

- Use brief, purposeful transitions for lot reveal, accepted bid, SOLD/UNSOLD and panel changes.
- Prefer transform/opacity animations; avoid expensive layout animations during active bidding.
- Keep all critical values visible without animation.
- Respect `prefers-reduced-motion`.
- Sound effects are optional and OFF by default. If added, provide an obvious mute control and never auto-play loud audio without user interaction.

### 15.5 Core UI components

Build reusable components such as:

- `AppShell`, `TopNav`, `PageContainer`, `PageHeading`
- `PrimaryButton`, `SecondaryButton`, `IconButton`, `ConfirmDialog`
- `AuthPanel`, `UserAvatar`, `DisplayNameForm`
- `AuctionModeCard`, `ComingSoonCard`
- `RoomCodeDisplay`, `CopyInviteButton`, `JoinRoomForm`
- `LobbyMemberCard`, `FranchiseSelectCard`, `ConnectionStatus`
- `PlayerSpotlight`, `BidPanel`, `CountdownTimer`, `NextBidLabel`
- `FranchiseScoreboard`, `PurseMeter`, `SquadCount`, `OverseasCount`
- `BidHistory`, `AuctionEventFeed`, `LotStatusBadge`
- `ResultsTeamCard`, `FinalSquadTable`, `EmptyState`, `ErrorState`, `LoadingSkeleton`

Every component must have loading, empty, disabled, error and responsive states where relevant. Do not build a button that has no working action.

## 16. Frontend architecture and TypeScript standards

### 16.1 Core stack

Use the existing Vite project and preserve the package manager/lockfile. Recommended libraries (only add what is needed):

- `react`, `react-dom`, TypeScript.
- `vite` and compatible `@vitejs/plugin-react`.
- React Compiler using the currently supported Vite integration for the installed plugin version.
- `@supabase/supabase-js`.
- `react-router-dom` (or the router already present in the scaffold).
- Tailwind CSS with the Vite plugin if the project does not already have a styling solution; otherwise keep the existing solution consistent.
- `lucide-react` for icons.
- `motion`/Framer Motion only for controlled UI transitions, not for timer logic.
- `zod` for runtime validation of forms and RPC response boundaries.
- `vitest`, React Testing Library and Playwright for tests.

Do not install multiple overlapping component libraries or state libraries without a clear need. Avoid unnecessary dependencies.

### 16.2 React Compiler

- Inspect the existing `vite.config.ts`, `package.json` and plugin versions first.
- Preserve the existing React Compiler setup if it is correct.
- If `@vitejs/plugin-react` is version 6 or later, use the current official Vite integration with `@rolldown/plugin-babel` and `reactCompilerPreset` as documented by React.
- If an older compatible plugin is already installed, use its supported configuration rather than blindly mixing both approaches.
- Run a production build and verify Compiler integration. Do not assume that adding a dependency automatically enables it.
- Do not overuse manual `useMemo`/`useCallback`/`memo` to compensate for unverified setup. Fix correctness first.

### 16.3 TypeScript

- Use strict TypeScript (`strict: true`, `noImplicitAny`, appropriate `noUncheckedIndexedAccess` where practical).
- Use `.tsx` for React components and `.ts` for non-UI modules.
- Define generated Supabase database types and keep them current after migrations.
- Define discriminated unions for room status, lot status, auction format, RPC success/error and realtime event types.
- Avoid `any`. Use `unknown` plus validation at untrusted boundaries.
- Validate server-returned JSON and imported CSV data.
- Centralize money/time/room-code formatting helpers. Do not duplicate calculations in multiple components.
- Keep React components focused; put auction rules and calculation functions in pure domain modules with unit tests.

### 16.4 State management

- Supabase/PostgreSQL remains authoritative.
- Use a small typed room-state layer/context/store for the currently open room; do not mirror the entire database globally.
- Keep transient UI state (modal open, selected tab, pending bid) separate from authoritative server state.
- Normalize state to avoid duplicated team/player/lot copies.
- Never update purse or mark bids accepted optimistically. An optimistic pending indicator is allowed, but authoritative values update only after RPC success or a committed realtime event.
- Throttle/debounce non-critical search/input work. Do not throttle bid submission in a way that delays user intent.

### 16.5 Suggested folder structure

Adapt this to the scaffold rather than deleting working files unnecessarily:

```text
src/
  app/
    App.tsx
    router.tsx
    providers.tsx
  components/
    ui/
    layout/
    feedback/
  features/
    auth/
      components/
      hooks/
      services/
      types.ts
    dashboard/
    room-create/
    room-join/
    lobby/
    auction/
      components/
      hooks/
      services/
      domain/
      types.ts
    results/
    profile/
    players/
  lib/
    supabase/
      client.ts
      database.types.ts
    errors/
    format/
    validation/
  hooks/
  styles/
  types/
  test/
supabase/
  config.toml
  migrations/
  seed.sql
  tests/
public/
  favicon.svg
  brand/
  images/
```

Responsibilities:

- `features/*/domain`: pure, deterministic business rules and type definitions.
- `features/*/services`: typed RPC calls and data access; no UI logic.
- `features/*/hooks`: React integration, subscriptions and lifecycle cleanup.
- `components/ui`: reusable generic controls.
- `lib/supabase`: one configured Supabase client and generated DB types.
- `supabase/migrations`: every database schema/function/policy/index change.
- `supabase/tests`: SQL/RLS tests.

## 17. Vercel deployment requirements

### 17.1 Vercel setup

- Import the existing Git repository into Vercel.
- Framework preset: Vite.
- Install command: `npm install` (or the package manager matching the committed lockfile).
- Build command: `npm run build`.
- Output directory: `dist`.
- Configure SPA fallback/rewrite so direct loads of `/room/:code`, `/auction/:code` and other client-side routes return `index.html`.
- Enable HTTPS and configure the production domain after the first successful deployment.
- Use Vercel Preview Deployments for branches/PRs; use production environment variables only in Production.

### 17.2 Environment separation

Maintain separate Supabase projects or at minimum separate environment configuration for development and production.

Vercel environments:

- Development: local Vite `.env.local` values.
- Preview: staging Supabase project/credentials where possible.
- Production: production Supabase URL and publishable key.

Never commit `.env`, `.env.local`, service secrets or database passwords. Keep `.env.example` with placeholder values only.

### 17.3 SPA routing

Create a `vercel.json` rewrite only if required by the Vite SPA deployment configuration. Verify a direct browser refresh on every protected route, especially `/room/:code`, `/auction/:code` and `/auction/:code/results`.

### 17.4 Deployment quality gate

A deployment is ready only when:

- `npm run typecheck` passes.
- `npm run lint` passes.
- `npm run test` passes.
- `npm run build` passes.
- Supabase migrations are applied to the intended project.
- RLS tests pass.
- Google OAuth redirect URLs and email auth URLs are configured for the Vercel domains.
- Realtime private channel authorization is verified.
- A two-browser end-to-end auction test passes on a Preview deployment.

## 18. Performance, reliability and user experience requirements

### 18.1 Responsiveness

- Landing page should feel immediate on a typical mobile connection.
- Lazy-load heavy routes such as the live auction console and results.
- Lazy-load player images and use width/height/aspect-ratio placeholders to prevent layout shifts.
- Keep assets compressed and use SVG for original icons/monograms where suitable.
- Avoid loading every player image or every historical bid on the initial route.
- Target Lighthouse 90+ for the mostly static landing experience where practical; measure the live auction route separately rather than hiding its realtime cost.

### 18.2 Live UI performance

- A countdown tick must not rerender the complete auction page, all team cards and all event history.
- Keep event payloads compact and subscribe only to the active room.
- Use a bounded event feed and pagination for history.
- Clean up Supabase channels/listeners on route changes and component unmount.
- Prevent duplicate subscriptions when React Strict Mode mounts effects in development.
- Do not repeatedly query the entire room state after every bid; use the committed event payload and periodic/reconnect snapshots.
- Do not block the main thread with CSV parsing, large player filtering or image generation during an auction.

### 18.3 Reliability

- Implement exponential backoff with jitter for realtime reconnect attempts.
- Display connection state: CONNECTED, RECONNECTING, OFFLINE.
- Disable bid submission while the connection/auth state is uncertain; explain the reason.
- Reconcile with a fresh authoritative snapshot after reconnect.
- Preserve the manager's franchise assignment after refresh, tab close/reopen and temporary disconnect.
- Treat RPC timeout as an unknown result until reconciled. Retry with the same idempotency key or fetch the current snapshot; never blindly submit a new bid ID.
- Ensure old requests cannot affect a newer lot by requiring both `lot_id` and expected room/lot version.
- Store the host's critical actions and all accepted bids in an auditable event history.

### 18.4 Accessibility

- Keyboard-accessible forms, dialogs, menus and bid controls.
- Visible focus rings and proper labels.
- WCAG AA contrast for normal text and important values.
- Do not rely on red/green alone to communicate state; always pair color with words/icons.
- Screen-reader labels for countdown and connection status. Avoid announcing every timer tick; announce meaningful transitions.
- Respect reduced motion and zoom/reflow.

## 19. Security and abuse prevention

- RLS enabled on all exposed tables.
- Private Realtime channels with room-membership authorization.
- No service-role key in browser code.
- No direct client mutation of auction-critical records.
- Server-side role checks for host controls and admin features.
- Validate every RPC parameter; enforce lengths and numeric ranges.
- Rate-limit room creation, join attempts, chat (if enabled), and bid requests per authenticated user/room.
- Use idempotency keys for bids and other retryable mutations.
- Escape/render display names as text; do not inject user-supplied HTML.
- Use strict allowed-origin configuration for OAuth and app redirects.
- Do not reveal room membership, emails or private room settings to a non-member.
- Add audit events for host kick/ban, settings changes, manual unsold, re-auction, pause/resume and end-auction.
- Add database constraints as the final defence against duplicate manager/team/player ownership.
- Do not log auth tokens, email OTPs, secrets or full sensitive request headers.

## 20. Testing strategy and acceptance criteria

The project is not complete because it looks correct. It is complete only when its auction rules, realtime behavior, permissions, responsive states and recovery paths pass tests.

### 20.1 Unit tests

Test pure functions for:

- Room-code normalization and formatting.
- Bid-increment ladders.
- INR lakh/crore formatting and parsing.
- Purse and minimum-squad affordability calculation.
- Overseas-player classification/counting.
- Squad capacity and role summary.
- Player-order generation and deterministic replay.
- Timer extension and maximum-extension cap.
- Room/lot state transition validation.
- Event-version filtering and duplicate event detection.

### 20.2 Database/RPC tests

Use SQL tests (pgTAP or equivalent) for:

- Unauthenticated user cannot create/join/read a private room.
- Authenticated non-member cannot read a room snapshot or subscribe to its channel.
- Valid user can join with a valid room code.
- Invalid, cancelled, full or started room cannot be joined.
- Two users cannot claim the same franchise.
- One user cannot claim two franchises in the same room.
- Non-host cannot change rules, start, pause, resume, kick, re-auction or end a room.
- A manager cannot bid for a different manager's franchise.
- Bid below minimum increment is rejected.
- Bid after deadline is rejected.
- Bid above purse/affordability reserve is rejected.
- Bid that violates squad or overseas limits is rejected.
- Duplicate player ownership is impossible.
- Duplicate `client_request_id` does not create duplicate bid records.
- Two simultaneous bids serialize correctly; current bid/high bidder is valid and state version advances once per accepted bid.
- Sale settlement deducts purse and adds squad ownership exactly once.
- Expired lot without bids becomes UNSOLD exactly once.
- Repeated settlement calls are safe and idempotent.
- Re-auction preserves original lot history and cannot duplicate ownership.
- Reconnecting member can fetch snapshot and continue with correct team/purse/lot.

### 20.3 Frontend/component tests

Test:

- Auth loading, success, cancellation and failure.
- Join form normalization and error feedback.
- Lobby availability and duplicate-team prevention.
- Disabled bid states and pending bid state.
- Accepted/rejected bid rendering.
- Countdown display and reconnect reconciliation.
- Host controls hidden/disabled for non-hosts.
- SOLD/UNSOLD transition UI.
- Empty, loading, error and completed states.

### 20.4 End-to-end multiplayer acceptance test

Run at least two separate browser contexts/users:

1. User A signs in and creates a private Mega room.
2. User A receives a room code and claims Franchise A.
3. User B signs in, joins using the code and claims Franchise B.
4. Both browsers see both participants and team claims without refresh.
5. Host starts auction; both browsers show the same player, lot ID and timer deadline.
6. User A bids; both browsers show the same accepted bid and high bidder.
7. User B bids a higher amount; both browsers update identically.
8. User A attempts a stale/too-low bid; database rejects it.
9. Timer expires; lot settles once and next player appears for both users.
10. A winning sale updates the correct squad and purse exactly once.
11. User B refreshes during a later lot and recovers the current state/team.
12. User A disconnects/reconnects; room remains correct.
13. A non-member attempts to access the room URL and is denied.
14. Complete the auction and confirm both users see identical final squads/results.

Repeat core flow for Mini and Legends formats.

### 20.5 Launch acceptance checklist

- [ ] Brand spelling is CricGOAT everywhere.
- [ ] No Solo vs AI flow is active; card says Coming Soon.
- [ ] Authentication uses Supabase Auth and minimal profile data.
- [ ] Room create/join/code/link work.
- [ ] Franchise ownership is unique and persistent.
- [ ] Mega, Mini and Legends have real backend configuration and player pools.
- [ ] Bid RPC is atomic, authenticated, idempotent and tested for concurrency.
- [ ] Realtime private room channels work and are RLS-protected.
- [ ] Timer is based on server deadline.
- [ ] Due-lot settlement works automatically with configured scheduler, and recovery fallback is tested.
- [ ] Purse/squad/overseas/player uniqueness constraints hold in the database.
- [ ] Refresh/reconnect does not corrupt the auction.
- [ ] Results are persisted and member-protected.
- [ ] Direct route refresh works on Vercel.
- [ ] Preview deployment two-user test passes.
- [ ] No secrets are exposed in frontend build output.

## 21. Implementation phases for Codex

Codex must work in small, testable phases. It must not attempt to build the complete product in one giant change.

### Phase 0 — Inspect and stabilize the existing scaffold

- Inspect the current repository, `package.json`, lockfile, Vite config, React/TypeScript setup and existing source files.
- Confirm strict TypeScript and React Compiler configuration.
- Do not replace the Vite project or recreate it.
- Configure lint, typecheck, test and build scripts.
- Establish the app shell, design tokens, route skeleton, Supabase client placeholder and `.env.example`.
- Keep a working local app.

**Exit gate:** lint, typecheck and production build pass; React Compiler setup verified.

### Phase 1 — Supabase foundation and authentication

- Inspect the connected Supabase project and identify the correct project reference before any mutation.
- Create versioned migrations for minimal profiles, franchises, player pools and initial core RLS.
- Configure Google OAuth and email OTP/magic link.
- Generate TypeScript database types.
- Build auth screens, protected routes and minimal profile setup.

**Exit gate:** sign-in/sign-out, refresh persistence, protected routes and initial RLS tests pass.

### Phase 2 — Room creation, join codes and lobby

- Create room/member/team schema and RPCs.
- Implement secure room-code generation/normalization and join rate limits.
- Build create wizard, dashboard, join form and lobby.
- Implement franchise claim and host controls.
- Implement private Realtime presence for lobby members.

**Exit gate:** two authenticated browser users can create/join/claim teams; duplicate team claims are rejected by the database.

### Phase 3 — Auction engine and correctness

- Implement player pools and seed/import process.
- Implement auction lots/order and state machine.
- Implement `start_auction`, `place_bid`, pause/resume, settlement and host override RPCs.
- Add database locks, constraints, events, idempotency and indexes.
- Write database concurrency and rules tests before completing visual polish.

**Exit gate:** critical SQL tests pass, including simultaneous bids, deadline rejection and exactly-once sale settlement.

### Phase 4 — Real-time auction interface

- Implement private room Broadcast events and authorization policies.
- Implement snapshot/version reconciliation and reconnect logic.
- Build player spotlight, countdown, bid panel, team scoreboard, event feed and host controls.
- Add auto-settlement scheduler if supported and safe fallback behavior.

**Exit gate:** two or more browser contexts observe identical auction state and can complete an auction without manual refresh.

### Phase 5 — Mega, Mini and Legends flows

- Complete distinct player-pool selection and format settings.
- Implement Mini retention/release phase and rules that are actually supported.
- Implement Legends pool and summaries.
- Verify each format uses the same tested auction engine.

**Exit gate:** end-to-end tests pass for all three modes.

### Phase 6 — Results, accessibility, performance and Vercel launch

- Build results and final squad views.
- Finish responsive behavior, loading/error/empty states and accessibility.
- Optimize route splitting/assets/live state rendering.
- Configure Vercel SPA routing, environment variables and OAuth redirects.
- Run Preview Deployment end-to-end tests and production checklist.

**Exit gate:** all launch acceptance criteria pass.

## 22. Mandatory Codex instructions

Paste or keep this instruction alongside the PRD when asking Codex to work in the project:

> You are the senior full-stack engineer implementing CricGOAT. Read `CricGOAT_PRD.md` completely before changing code. The existing project was created with Vite and must remain Vite + React + TypeScript + React Compiler. Vercel hosts the frontend. Supabase is the only backend.
>
> Start by inspecting the existing project; do not overwrite or recreate it. Inspect `package.json`, lockfile, Vite configuration, TypeScript settings and all existing code relevant to the task. Check the connected Supabase integration and verify the exact project reference before making database changes. If the connected project is not clearly the intended development project, stop before applying migrations and report what must be confirmed.
>
> The v1 product is authenticated multiplayer only. Implement Mega, Mini and Legends auctions. Solo vs AI is a disabled “Coming Soon” card only. Do not implement guest users, AI bots, AI scout ratings, trades, public matchmaking or spectators in v1.
>
> Treat PostgreSQL as the single source of truth. Never accept a bid, change the purse, assign a franchise, sell a player or advance a lot from client-side state. Implement critical commands as secure, atomic Supabase database functions with membership/role checks, row locks, database constraints and idempotency keys. Broadcast only committed changes through authorized private Realtime room channels. Use Presence only for online indicators. The countdown is derived from a server-owned timestamp.
>
> Keep all database changes in `supabase/migrations`. Use the connected Supabase integration to inspect/apply the intended migrations when available, but do not drop existing tables/data or make destructive production changes. Enable and test RLS on every exposed table. Never expose a Supabase secret/service-role key in the browser or a `VITE_` variable.
>
> Build in the phases in this PRD. Do not proceed to the next phase until the current phase's exit gate passes. Use strict TypeScript, typed Supabase queries/RPCs, runtime validation at external boundaries, clean feature-based architecture and accessible responsive components. Do not create fake controls or hardcode fake live stats. After each phase, run typecheck, lint, tests and production build; fix all failures and summarize changed files, migrations, commands, tests and outstanding configuration.
>
> If a requirement is ambiguous, choose the safest implementation consistent with this PRD and document the assumption. Do not silently invent official IPL rules, official season data, player statistics or licensed assets.

### Phase 0 Codex task prompt

Use this first. Do not ask Codex to build all auction features in its first response.

```text
Read CricGOAT_PRD.md completely. Inspect the existing Vite project, package.json, lockfile, Vite config, tsconfig, ESLint config and current source tree.

Implement Phase 0 only:
- Preserve the existing project and Vite setup.
- Ensure React + TypeScript strict mode is configured correctly.
- Verify and correctly configure React Compiler using the official integration compatible with the installed @vitejs/plugin-react version.
- Set up routing and a clean app shell.
- Establish the CricGOAT design tokens and global styles.
- Create a responsive navigation/layout skeleton and placeholder pages for the routes in the PRD.
- Create the Supabase client module using only VITE_SUPABASE_URL and VITE_SUPABASE_PUBLISHABLE_KEY.
- Add .env.example with placeholders only.
- Add typecheck, lint, test and build scripts if missing.
- Do not create auction logic yet and do not modify the connected Supabase database in this phase.
- Do not add Solo vs AI functionality; only show its Coming Soon presentation.

Run typecheck, lint, tests and npm run build. Fix errors. Report the exact files changed, dependencies added/removed, React Compiler verification, commands run and any manual setup remaining.
```

## 23. Future backlog (not part of v1 acceptance)

Only consider these after the multiplayer platform is stable and tested:

- Solo vs AI with locally simulated or server-assisted rival managers.
- AI squad analysis and tactical ratings.
- Spectator mode and public share links.
- Room chat and reactions.
- Player trading.
- Custom team and player imports for user-created formats.
- Big-screen/projector mode.
- Downloadable squad posters and share cards.
- Personal auction statistics and season history.
- More cricket leagues/formats beyond IPL-style auctions.

Future features must reuse the same secure auction engine and must not weaken the privacy or fairness guarantees of v1.

## 24. Official technical references

Use current official documentation during implementation. Confirm version-specific installation details against the actual installed dependencies; do not blindly copy an older configuration snippet.

- React Compiler installation (including Vite integration): https://react.dev/learn/react-compiler/installation
- Supabase Realtime database subscriptions and Broadcast recommendation: https://supabase.com/docs/guides/realtime/subscribing-to-database-changes
- Supabase Realtime authorization and private channels: https://supabase.com/docs/guides/realtime/authorization
- Supabase Broadcast: https://supabase.com/docs/guides/realtime/broadcast
- Supabase Row Level Security: https://supabase.com/docs/guides/database/postgres/row-level-security
- Supabase database functions / RPC: https://supabase.com/docs/guides/database/functions
- Supabase Cron: https://supabase.com/docs/guides/cron
- Supabase scheduling Edge Functions: https://supabase.com/docs/guides/functions/schedule-functions
- Vercel Vite deployment: https://vercel.com/docs/frameworks/frontend/vite

---

**Definition of done:** CricGOAT is ready for its first public release only when two or more authenticated users can create/join a private room, claim different franchises, run a complete Mega/Mini/Legends auction in synchronized real time, reconnect without losing state, and see identical final results — with every critical action validated and committed by Supabase, and the Vite frontend deployed successfully on Vercel.

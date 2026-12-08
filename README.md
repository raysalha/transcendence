# *This project has been created as part of the 42 curriculum by [rsalha](https://profile-v3.intra.42.fr/users/rsalha) & [monasser](https://profile-v3.intra.42.fr/users/monasser).*

**Official repository name:** `ft_transcendence` · **Product name:** **42 Party**

## Description

**42 Party** is an online Mario Party-style board game: a party of up to four players rolls dice, buys items, collects stars, triggers board events, and competes in minigames at the end of each round. You can host a room and invite friends, or play offline against bots. It is a full web application with a React frontend, a TypeScript/Express backend, a PostgreSQL database, and a dedicated headless Godot game server that owns all authoritative game state.

Key features:

- Four-player turn-based board with dice, shops, Boo steals, bank, stars, items, and path choices.
- Five rotating minigames, including 2v2 Speed Hockey with ranked teams and difficulty-based bots.
- Online rooms with invites, reconnect grace, turn-order roll-off, and authoritative server state.
- Offline/local play with the same Godot game codebase, including a minigame practice menu.
- Accounts with email/password, Google OAuth 2.0, TOTP two-factor authentication, and guest sessions.
- Profiles with avatars, friends, real-time chat, match history, statistics, achievements, and minigame leaderboards.
- Admin analytics dashboard, survey, and accessible Privacy Policy / Terms of Service pages.

## Instructions

### Prerequisites

- Docker and Docker Compose (the whole stack runs in containers).
- A Godot 4.7.2 binary used only to build the game server and web client; set `GODOT=/path/to/godot` when it is not at the Makefile default.
- Node.js 22 and npm if you want to run frontend/backend commands outside Docker.
- Google Chrome (required by the subject); Firefox and Brave were also tested.
- Free local ports 3000 (API), 8080 (web app). Production uses 3001 and 8081; the Godot server listens on 9999 on an internal Docker network only.
- Development serves the web app and API over HTTPS with locally generated certificates (`make certs`), matching production cookie and WebSocket behavior. Certificate generation needs only `openssl` and Docker; `mkcert` and `certutil` are optional, and no `sudo` is required.

### Configuration

1. Copy the example environment file: `cp .env.example .env`.
2. Fill in the values you need. **Never commit `.env`** — it is ignored by Git.
   - PostgreSQL: `POSTGRES_USER`, `POSTGRES_PASSWORD`, `POSTGRES_DB`, `POSTGRES_HOST`, `POSTGRES_PORT`, and matching `DATABASE_URL`.
   - Security: `JWT_SECRET` (e.g. `openssl rand -base64 48`) and `GAME_RESULTS_SECRET` (e.g. `openssl rand -hex 32`).
   - Google sign-in: `GOOGLE_CLIENT_ID`, `GOOGLE_CLIENT_SECRET`, `GOOGLE_REDIRECT_URI`. For local HTTPS use `https://localhost:3000/auth/google/callback` and register that exact URI in Google Cloud.
   - Optional/commented values in `.env.example`: `REFRESH_TOKEN_TTL_DAYS`, `UPLOAD_DIR`.
3. Prisma migrations and client generation run automatically in the backend container entrypoint.

### Run locally

```sh
make run
```

`make run` generates the local development certificates, builds the Godot headless server and the Godot Web export, then runs `docker compose up --build` for `postgres`, `backend`, `godot-server`, `frontend`, and `tls-proxy`. The small `tls-proxy` Nginx service terminates HTTPS on ports 3000 and 8080 and proxies to the plain-HTTP API and Vite containers, so the application code is unchanged.

- Web app: https://localhost:8080
- API: https://localhost:3000 (`/health` is available)
- For LAN play, open `https://<host-IP>:8080` on either device. For example, `https://192.168.0.100:8080` uses `https://192.168.0.100:3000` for the API and chat, and `wss://192.168.0.100:3000/game` for the game.
- Plain HTTP on either port redirects to HTTPS (e.g. `http://localhost:8080` → `https://localhost:8080`).
- The browser game connects to the Godot server through the authenticated `/game` WebSocket proxy in the backend; port 9999 is not published.

`make certs` (also run automatically by `make run`) creates a certificate for `localhost` and the host's current IP addresses in `certs/`. With `mkcert` installed it uses the mkcert CA; otherwise it generates the CA with `openssl` and imports it into the Chrome/Chromium and Firefox NSS stores. When the host has no `certutil`, the import runs NSS tools in the project's `nginx:1.27-alpine` image, so no `sudo` or extra host packages are needed. Close the browser before running it, then reopen it so the trust store is reloaded. On each LAN device, trust the public CA certificate (`certs/local-ca.pem` for OpenSSL or `rootCA.pem` from `mkcert -CAROOT`). If the host IP changes while the stack is running, run `make certs` and `docker compose restart tls-proxy`.

Useful commands: `make certs-force` (regenerate dev certificates), `make stop` (stop containers), `make clean` (also remove volumes), `make server` / `make webclient` (rebuild only the Godot artifacts), `make re` (rebuild images without cache).

### Run in production mode

Create `.env.prod`, then run `make prod`. This uses `docker-compose.prod.yml`, builds the production targets, publishes the web app on 8081 and the API on 3001 **on loopback only** (the TLS tunnel runs on the host and reaches them locally), and serves the built frontend with Nginx. All browser traffic reaches these services over HTTPS through the tunnel; plain HTTP stays inside the host and Docker networks. Requests that reach the origin over HTTP are redirected to HTTPS; also enable Cloudflare's **Always Use HTTPS** setting so the redirect happens at the edge. `make prod-logs` follows logs; `make stop-prod` stops it.

The tunnel routes the public web domain to port 8081 and `api.<web-domain>` to port 3001, preserving the public Host header. Set `GOOGLE_REDIRECT_URI` to the exact callback registered with Google, such as `https://api.example.com/auth/google/callback`. Google sign-in supports localhost or a registered domain. For a raw LAN IP, use guest or password sign-in. [Google redirect URI rules](https://developers.google.com/identity/protocols/oauth2/web-server#uri-validation)

### Health checks and verification

- Production Compose defines health checks for PostgreSQL (`pg_isready`), the Godot server (TCP 9999), the backend (`/health`), and the frontend (Nginx HTTP). The backend Dockerfile also declares a `/health` HEALTHCHECK.
- Verify a local run with `curl --cacert certs/local-ca.pem https://localhost:3000/health` (or `curl -k` when using mkcert) and `docker compose ps`.
- Frontend checks: `cd frontend && npm run build`. Godot scripts can be parsed with `godot --headless --editor --quit --path godot-game`.

## Team Information

| Member | Roles | Responsibilities |
|---|---|---|
| **rsalha** (~60%) | Product Owner, Tech Lead / Architect, Developer | Defined the product vision and priorities, validated completed work, co-owned the architecture, and implemented the board logic, online architecture, several minigames, and Google OAuth 2.0. |
| **monasser** (~40%) | Project Manager / Scrum Master, Tech Lead / Architect, Developer | Organized weekly meetings and tracked progress, co-owned technical decisions, and implemented chat, profile/profile management, several minigames, extra board-game features, and TOTP 2FA. |

Both members are developers and both contributed to the frontend and backend stack. The 60/40 split reflects availability: monasser was working an internship during part of the project and could contribute less.

## Project Management

- **Organization:** weekly in-person meetings, with most work done together in the same workspace. Work was split by area after the shared stack was in place (board/game/online architecture vs. social web features).
- **Task tracking:** bugs were fixed immediately during most of the project; GitHub Issues were used to manage bugs in the final stages.
- **Communication:** in person on campus, WhatsApp outside campus.
- **Validation:** each member tested their own features, then the other member tested them further after branches were merged.

## Technical Stack

- **Frontend:** React 19, React Router 7, Tailwind CSS 4, Vite 6, TypeScript 5.7; Socket.IO client for real-time events.
- **Backend:** Node.js 22, Express 5, TypeScript (run with `tsx`), Zod validation.
- **Database:** PostgreSQL 18, accessed with Prisma 6. Chosen for clear relations, transactions, and typed queries across users, matches, and minigame results.
- **Game:** Godot 4.7.2. A headless authoritative server owns board and minigame state; the same codebase is exported to Web and embedded in the React app.
- **Auth/security:** bcrypt password hashing, JWT access tokens, refresh-token cookies, `googleapis` for Google OAuth 2.0, `otplib` + `qrcode` for TOTP 2FA.
- **Supporting libraries:** `ws` (browser-to-Godot game proxy), Socket.IO (chat/presence), `multer` + `sharp` (avatar uploads), Prisma Client.
- **Infrastructure:** Docker Compose for development, production Compose targets with Nginx 1.27 and health checks; a TLS tunnel runs on the host in production; all browser connections use HTTPS.

### Why these choices

- We picked widely documented, straightforward tools that satisfied many subject modules at once with the least friction.
- We first tried Phaser for better JavaScript integration, but Godot's web export turned out to be good enough and made building a complete game much easier.
- The game server was initially part of the TypeScript backend. We moved it to a dedicated headless Godot server so online and offline play share exactly the same game code, with the server authoritative over state and results.
- PostgreSQL plus Prisma gave us a clear schema with well-defined relations and safe migrations for match and minigame history.
- Docker Compose satisfies the single-command deployment requirement and keeps Postgres, API, game server, and frontend isolated.

## Database Schema

```mermaid
erDiagram
    User ||--o{ RefreshToken : "has"
    User ||--o{ LoginChallenge : "has"
    User ||--o{ Message : "sends"
    User ||--o{ Message : "receives"
    User ||--o{ FriendRequest : "sends"
    User ||--o{ FriendRequest : "receives"
    User ||--o{ GameMatchPlayer : "plays"
    User ||--o{ MinigameResult : "records"
    User ||--o{ UserAchievement : "unlocks"
    GameMatch ||--|{ GameMatchPlayer : "contains"
    GameMatch ||--o{ MinigameResult : "contains"
```

- **User** (`users`): UUID `id`; unique `email`, `username`, and `googleId`; `passwordHash`, `displayName`, `avatarUrl`, `isGuest`, `twoFactorEnabled`, `twoFactorSecret`, `isAdmin`, survey fields (`surveyCompleted`, `marioPartyFamiliarity`, `is42Student`, `intraUsername`), `termsAcceptedAt`, `createdAt`. Central entity linked to sessions, social data, and game records.
- **RefreshToken** (`refresh_tokens`) / **LoginChallenge** (`login_challenges`): UUID `id`, expiry timestamps, and a cascading `userId` relation. Support JWT refresh sessions and 2FA login challenges.
- **Message** (`Message`): integer `id`, `content`, `senderId`, `receiverId`, `createdAt`; two relations to `User`. Persists chat history.
- **FriendRequest** (`FriendRequest`): UUID `id`, `senderId`, `receiverId`, `status` enum (`PENDING` / `ACCEPTED` / `DECLINED`), timestamps; unique per sender/receiver pair. Drives friends lists and presence.
- **GameMatch** (`game_matches`): UUID `id`, unique `gameId`, `roomId`, `maxTurns`, `totalTurns`, `durationSeconds`, `startedAt`, `endedAt`. One finished board match.
- **GameMatchPlayer** (`game_match_players`): UUID `id`, `matchId`, `userId`, `playerNumber`, `playerName`, `characterId`, `placement`, `stars`, `coins`, `isWinner`. Per-player final results; unique per match and player/seat.
- **MinigameResult** (`minigame_results`): UUID `id`, `matchId`, `gameId`, `minigameId`, `roundNumber`, `userId`, `playerNumber`, `playerName`, `score`, `placement`, `coinsEarned`, `createdAt`. Unique per game/minigame/round/player; powers stats and leaderboards.
- **UserAchievement** (`user_achievements`): UUID `id`, `userId`, `achievementId`, `unlockedAt`; unique per user and achievement. Persists unlocked achievements.

## Features List

| Feature | Team member(s) | Description |
|---|---|---|
| Email/password sign-up and login, hashed passwords | Both | Basic account management with bcrypt password hashing and validated forms. |
| JWT access tokens and refresh sessions | Both | Short-lived access tokens plus HttpOnly refresh cookies and a session-management page. |
| Google OAuth 2.0 sign-in | rsalha | Sign in with a Google account and link `googleId` to the local user. |
| TOTP two-factor authentication | monasser | QR-code setup, TOTP verification at login, and recovery/login challenges. |
| Guest sessions | monasser | Temporary accounts can play locally, join rooms, and try solo minigames. |
| Profiles and avatar management | monasser | Public profile pages, editable display names, validated avatar upload/resize with a default avatar. |
| Friends and online presence | monasser | Send/accept friend requests, see friends and who is connected. |
| Real-time chat | monasser | Socket.IO messages with persisted history, linkified text, friend picker, and profile links. |
| Board game (offline and online) | rsalha (core logic), monasser (extra features), both | Dice rolls, movement paths, shops, Boo, bank, stars, items, turn order, and match completion. |
| Online rooms and invites | rsalha (architecture), both | Host/join rooms, configure settings, add bots, invite friends, and reconnect after drops. |
| Godot Web client embedded in React | rsalha | The game is exported to Web and launched from the game page. |
| Minigame catalog and practice menu | rsalha | Five minigames usable in matches and individually from the practice menu. |
| AI opponents | rsalha | Bot decisions for rolls, paths, items, encounters, and minigames with three difficulty tiers. |
| Match history, stats, and achievements | rsalha | Per-user match/minigame statistics, unlocked achievements, and detailed result history. |
| Minigame leaderboards | rsalha | All-time best online score per minigame with per-game tabs. |
| Admin dashboard and survey | rsalha | Admin-only activity metrics/charts and a survey shown to registered users. |
| Privacy Policy and Terms of Service | monasser | Accessible legal pages linked from the site footer. |
| Containerization, migrations, health checks | Both | Single-command Docker Compose stack with automatic Prisma migrations and health checks. |

## Modules

The subject requires at least 14 points. We implemented **18 modules for 25 points** (7 Major × 2 + 11 Minor × 1). All implemented modules are listed below; the subject caps bonus points beyond the required 14 at 5, and only modules validated during evaluation count toward the final score.

| Module (subject category) | Tier | Points | Implementation and justification | Member(s) |
|---|---|---|---|---|
| Frontend framework — React (Web) | Minor | 1 | React 19 + Vite + React Router provide structure, routing, and a component ecosystem. | Both |
| Backend framework — Express (Web) | Minor | 1 | Express 5 + TypeScript organize REST routes and middleware. | Both |
| ORM — Prisma (Web) | Minor | 1 | Prisma schema, migrations, and typed queries for every database table. | Both |
| Google OAuth 2.0 (User Management) | Minor | 1 | `googleapis`, Google button, and OAuth callback linked to a local account. | rsalha |
| Complete TOTP 2FA (User Management) | Minor | 1 | `otplib` + `qrcode` setup flow and TOTP login verification. | monasser |
| Design system with reusable components (Web) | Minor | 1 | Tailwind theme (colors/typography/icons) and 12+ shared UI components. | Both |
| Complete web-based game (Gaming) | Major | 2 | A full turn-based board game with items, events, stars, and rounds; the core project idea. | Both |
| Remote players (Gaming) | Major | 2 | Authenticated `/game` WebSocket proxy to a headless Godot server; friends can play in separate browsers. | rsalha |
| Multiplayer, more than two players (Gaming) | Major | 2 | Four seats per room, human or bot, with seat-based turn order. | rsalha |
| Standard user management and authentication (User Management) | Major | 2 | Profiles, editable details, avatar upload with default, friends, online status, and profile pages. | monasser |
| User interaction: chat, profiles, friends (Web) | Major | 2 | Real-time chat, public profiles, friend requests, and friends lists. | monasser |
| Real-time features via WebSockets (Web) | Major | 2 | Socket.IO presence/messages and a WebSocket game transport with graceful disconnects and broadcasts. | rsalha, both |
| AI opponent (AI) | Major | 2 | Bot policy for board decisions and minigame play with easy/normal/hard behavior. | rsalha |
| Game statistics and match history (User Management) | Minor | 1 | Persisted matches, minigame results, achievements, profile stats, and leaderboards. | rsalha |
| Game customization (Gaming) | Minor | 1 | Room settings for map, turn limit, characters, and bot difficulty. | monasser, both |
| Additional browsers (Accessibility) | Minor | 1 | Tested in Chrome, Firefox, and Brave with consistent behavior. | Both |
| Gamification: achievements, leaderboards, rewards (Gaming) | Minor | 1 | Persistent achievement catalog with unlock states in the profile, best-score leaderboards, and coin rewards stored per minigame result. Builds on the stats module to reward continued play. | Both |
| User activity analytics and insights dashboard (User Management) | Minor | 1 | Admin-only dashboard with live user/in-game counts and pie charts of users, matches, messages, friendships, and survey answers. | Both |

There are no "Modules of choice" (custom modules); every claimed module comes from a named subject category.

## Individual Contributions

### rsalha (~60%) — Product Owner, Tech Lead, Developer

- Designed the product vision and feature priorities and validated completed work.
- Built the authoritative board-game logic: turns, phases, movement, encounters, items, stars, and end-of-match ranking.
- Designed the online architecture: dedicated headless Godot server, trusted identity attach, WebSocket proxy, reconnect handling, and internal match-result reporting.
- Implemented several minigames, including core simulation and reward logic, and bot behavior.
- Implemented Google OAuth 2.0 sign-in.
- Leaderboards, statistics, achievements, admin dashboard, survey.

### monasser (~40%) — Project Manager, Tech Lead, Developer

- Organized weekly meetings, tracked progress, and communicated with the team.
- Implemented chat, profile pages and profile management, including avatar handling.
- Implemented several minigames and extra board-game features.
- Implemented TOTP two-factor authentication.
- Friends, legal pages.

### Done together

- Frontend/backend stack, project structure, Docker Compose setup, database schema and migrations.
- Testing, and code review.

### Challenges and how we overcame them

- **Game engine choice:** Phaser offered easier JavaScript integration, but Godot's web export was good enough and made game creation faster, so we switched.
- **One codebase for online and offline:** the game server started inside the TypeScript backend; moving it to a dedicated headless Godot server let both modes share the same authoritative code.
- **Fewer working hours:** we adjusted the task split to roughly 60/40 and coordinated weekly so monasser's internship did not block delivery.

## Legal, compatibility, and credits

- Privacy Policy and Terms of Service are linked from the site footer and describe collected data, cookies, retention, acceptable use, and account deletion.
- Tested in the latest stable Google Chrome, Firefox, and Brave.

## Resources

Classic references used while building the project:

- [React documentation](https://react.dev/) — frontend components, state, and routing.
- [Prisma documentation](https://www.prisma.io/docs) — schema, migrations, and typed queries.
- [Godot Engine documentation](https://docs.godotengine.org/) — game scenes, headless export, and Web export.
- [MDN WebSocket API](https://developer.mozilla.org/en-US/docs/Web/API/WebSocket_API) — real-time game transport.
- [Google OAuth 2.0 documentation](https://developers.google.com/identity/protocols/oauth2) — Google sign-in.

**How AI was used:** AI chatbots assisted throughout the project, most heavily with frontend design, debugging, and complex game/backend features; AI code agents were used for parts of the UI and for tricky logic in the Godot game and backend. AI also helped draft the Privacy Policy and Terms of Service text, which we reviewed for this project. Both members reviewed, tested, and took responsibility for all committed code.

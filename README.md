# 2-4-24

Multiplayer dice game. Qualify with a 2 and a 4, bank your score, win the round. Best of 1, 3, or 5.

---

## Project Structure

```
2-4-24/
├── Package.swift                     ← Local Swift Package (shared models)
├── Shared/
│   ├── Constants.swift               ← Supabase config, table names, game constants
│   └── Models/
│       ├── Profile.swift
│       ├── Game.swift
│       ├── GamePlayer.swift
│       ├── Round.swift
│       └── Turn.swift
├── 2-4-24 iOS/
│   ├── App/App.swift                 ← @main entry point
│   ├── Views/                        ← AuthView, HomeView, LobbyView, GameView, RevealView, LeaderboardView
│   ├── Services/
│   │   ├── SupabaseService.swift     ← Singleton SupabaseClient
│   │   ├── AuthService.swift         ← Phone OTP auth + profile management
│   │   └── GameService.swift         ← Game CRUD + Realtime subscriptions
│   └── Components/
│       └── DiceSceneView.swift       ← SceneKit 3D dice UIViewRepresentable
├── 2-4-24 Watch/
│   ├── App/WatchApp.swift
│   ├── Views/
│   │   ├── WatchGameView.swift       ← Crown/tap dice game UI
│   │   └── WatchDiceView.swift       ← Lightweight 2D SwiftUI dice
│   └── Services/
│       └── WatchConnectivityService.swift ← WCSession bridge to iPhone
└── 2-4-24 iMessage/
    └── MessagesViewController.swift  ← MSMessagesAppViewController
```

---

## Xcode Setup (required — do this once)

### 1. Create the Xcode project

1. Open Xcode → **File → New → Project**
2. Choose **iOS → App**, name it `2-4-24`
3. Set Organization Identifier, Interface: **SwiftUI**, Language: **Swift**
4. Save to the `2-4-24/` folder created by this scaffold

### 2. Add targets

- **File → New → Target → watchOS → Watch App** — name it `2-4-24 Watch`
- **File → New → Target → iOS → iMessage Extension** — name it `2-4-24 iMessage`

### 3. Add the local Swift Package (shared models)

1. **File → Add Package Dependencies…**
2. Click **Add Local…** and select the `2-4-24/` folder (where `Package.swift` lives)
3. Link `TwoFourTwentyFour` library to all three targets (iOS app, Watch extension, iMessage extension)

### 4. Add Supabase via SPM

1. **File → Add Package Dependencies…**
2. Paste: `https://github.com/supabase/supabase-swift`
3. Choose **Up to Next Major Version** from `2.0.0`
4. Link `Supabase` to the **iOS app target only** (Watch and iMessage use the shared models, not the SDK directly)

### 5. Fill in your Supabase anon key

Open `Shared/Constants.swift` and replace `YOUR_SUPABASE_ANON_KEY` with the key from:

> **Supabase Dashboard → Project Settings → API → Project API keys → anon public**

### 6. Add files to each target

Drag-add the scaffold files to each Xcode target's group:

| Folder | Target(s) |
|---|---|
| `2-4-24 iOS/` | iOS app |
| `2-4-24 Watch/` | Watch app extension |
| `2-4-24 iMessage/` | iMessage extension |

(The `Shared/` folder is included via the local Swift Package — do **not** manually add those files to a target.)

### 7. Capabilities

- **iOS target**: Background Modes → none required; add Push Notifications if you want Supabase realtime over APNs
- **Watch target**: WatchConnectivity is linked automatically
- **iMessage target**: No extra capabilities needed

---

## Supabase Setup

Run the following SQL in your Supabase SQL Editor to create the schema:

```sql
-- Enable UUID extension
create extension if not exists "pgcrypto";

-- Profiles
create table public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  phone text unique not null,
  display_name text not null,
  created_at timestamptz default now()
);
alter table public.profiles enable row level security;
create policy "Users can read all profiles" on public.profiles for select using (true);
create policy "Users can update own profile" on public.profiles for update using (auth.uid() = id);
create policy "Users can insert own profile" on public.profiles for insert with check (auth.uid() = id);

-- Games
create table public.games (
  id uuid primary key default gen_random_uuid(),
  room_code text unique not null,
  round_format int not null check (round_format in (1,3,5)),
  status text not null default 'waiting' check (status in ('waiting','active','complete')),
  current_round int not null default 1,
  created_by uuid not null references public.profiles(id),
  created_at timestamptz default now()
);
alter table public.games enable row level security;
create policy "Any auth user can read games" on public.games for select using (auth.role() = 'authenticated');
create policy "Auth user can insert games" on public.games for insert with check (auth.uid() = created_by);
create policy "Host can update game" on public.games for update using (auth.uid() = created_by);

-- Game Players
create table public.game_players (
  id uuid primary key default gen_random_uuid(),
  game_id uuid not null references public.games(id) on delete cascade,
  player_id uuid not null references public.profiles(id),
  round_wins int not null default 0,
  joined_at timestamptz default now(),
  unique (game_id, player_id)
);
alter table public.game_players enable row level security;
create policy "Players in game can read" on public.game_players for select using (auth.role() = 'authenticated');
create policy "Players can join" on public.game_players for insert with check (auth.uid() = player_id);
create policy "System can update wins" on public.game_players for update using (auth.role() = 'authenticated');

-- Rounds
create table public.rounds (
  id uuid primary key default gen_random_uuid(),
  game_id uuid not null references public.games(id) on delete cascade,
  round_number int not null,
  status text not null default 'rolling' check (status in ('rolling','complete'))
);
alter table public.rounds enable row level security;
create policy "Auth users can read rounds" on public.rounds for select using (auth.role() = 'authenticated');
create policy "Auth users can insert rounds" on public.rounds for insert with check (auth.role() = 'authenticated');
create policy "Auth users can update rounds" on public.rounds for update using (auth.role() = 'authenticated');

-- Turns
create table public.turns (
  id uuid primary key default gen_random_uuid(),
  round_id uuid not null references public.rounds(id) on delete cascade,
  player_id uuid not null references public.profiles(id),
  dice_state jsonb not null default '[]',
  roll_count int not null default 0,
  final_score int,
  qualified bool,
  status text not null default 'rolling' check (status in ('rolling','banked')),
  created_at timestamptz default now()
);
alter table public.turns enable row level security;
create policy "Auth users can read turns" on public.turns for select using (auth.role() = 'authenticated');
create policy "Player can insert own turn" on public.turns for insert with check (auth.uid() = player_id);
create policy "Player can update own turn" on public.turns for update using (auth.uid() = player_id);

-- Realtime
alter publication supabase_realtime add table public.turns;
alter publication supabase_realtime add table public.games;
```

---

## Auth (Phone OTP)

Supabase Dashboard → **Authentication → Providers → Phone** — enable it and configure your SMS provider (Twilio, Vonage, etc.).

---

## Game Rules

- **Qualify**: Keep a 2 AND a 4 (they don't add to your score)
- **Score**: Sum of all other kept dice
- **Roll rule**: Must keep at least 1 new die per roll (enforced in `GameView` via `keptCountBeforeRoll`)
- **Max rolls**: 3
- **Win condition**: Best of N rounds (1, 3, or 5)

---

## Open TODOs

- [ ] Replace `YOUR_SUPABASE_ANON_KEY` in `Constants.swift`
- [ ] Replace App Store URL placeholder in `MessagesViewController.swift`
- [ ] Wire iPhone `GameService` to push `WatchGameState` over WCSession when game state changes
- [ ] Add Supabase Realtime subscription to `games` table for lobby player list refresh
- [ ] SceneKit roll animation: call `DiceSceneView.animateRoll(in:dice:completion:)` from `GameView`
- [ ] Add push notification entitlement if background realtime updates are needed

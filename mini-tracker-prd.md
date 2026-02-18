# Miniature Tracker — Product Requirements Document

## Overview

A fast, minimal web UI for tracking tabletop miniature collections. Built in Rust throughout. Designed for offline-first use with backend sync. The guiding principle: **small, tight, fast** — no unnecessary code, no unnecessary dependencies.

---

## Technology Stack

### Backend
- **Language:** Rust
- **Framework:** Axum (minimal, fast, async)
- **Database:** SQLite via `sqlx` (async, compile-time checked queries)
  - Single file, zero-config, perfect for local-first
  - Scales well for dashboards with indexed queries
  - Trivial to embed alongside the backend binary
- **Sync:** REST API over HTTP; client pushes local changes, server merges via last-write-wins with conflict logging

### Frontend
- **Language:** Rust compiled to WebAssembly
- **Framework:** Leptos (reactive, SSR-capable, minimal JS, excellent perf)
- **Styling:** Plain CSS — no framework, no Tailwind — hand-written minimal stylesheet
- **Build:** `trunk` for WASM bundling

### Data Flow
```
Browser (Leptos/WASM)
  ↕ IndexedDB (local cache + offline queue)
  ↕ HTTP/JSON
Backend (Axum)
  ↕ SQLite
```

---

## Core Data Model

```sql
-- Games (e.g. Warhammer 40K, Age of Sigmar)
CREATE TABLE games (
    id INTEGER PRIMARY KEY,
    name TEXT NOT NULL UNIQUE,
    created_at INTEGER NOT NULL
);

-- Factions / Armies (e.g. Space Marines, Stormcast Eternals)
CREATE TABLE factions (
    id INTEGER PRIMARY KEY,
    game_id INTEGER NOT NULL REFERENCES games(id),
    name TEXT NOT NULL,
    UNIQUE(game_id, name)
);

-- Sub-factions (e.g. Ultramarines, Hammers of Sigmar)
CREATE TABLE subfactions (
    id INTEGER PRIMARY KEY,
    faction_id INTEGER NOT NULL REFERENCES factions(id),
    name TEXT NOT NULL,
    UNIQUE(faction_id, name)
);

-- The miniature catalogue (canonical names for autocomplete)
CREATE TABLE miniature_catalogue (
    id INTEGER PRIMARY KEY,
    name TEXT NOT NULL,
    faction_id INTEGER REFERENCES factions(id),
    subfaction_id INTEGER REFERENCES subfactions(id)
);

-- User's actual collection entries
CREATE TABLE collection (
    id INTEGER PRIMARY KEY,
    catalogue_id INTEGER REFERENCES miniature_catalogue(id),
    custom_name TEXT,             -- if not from catalogue
    quantity INTEGER NOT NULL DEFAULT 1,
    status TEXT NOT NULL CHECK(status IN ('unassembled','assembled','painted')),
    game_id INTEGER REFERENCES games(id),
    faction_id INTEGER REFERENCES factions(id),
    subfaction_id INTEGER REFERENCES subfactions(id),
    notes TEXT,
    updated_at INTEGER NOT NULL,  -- unix ms, used for sync
    synced_at INTEGER             -- null = pending sync
);

CREATE INDEX idx_collection_status ON collection(status);
CREATE INDEX idx_collection_faction ON collection(faction_id);
CREATE INDEX idx_miniature_catalogue_name ON miniature_catalogue(name);
```

---

## Phased Development Plan

### Phase 1 — Skeleton (Week 1)

**Goal:** Runnable app, blank slate, CI green.

**Deliverables:**
- Axum server serving a health endpoint (`GET /health`)
- SQLite DB initialised via embedded migrations (`sqlx migrate`)
- Leptos WASM frontend served as static assets by Axum
- `trunk` build pipeline wired up
- Basic project structure: `crates/api`, `crates/app` (frontend), `crates/db`
- Unit tests: migration runs cleanly, health endpoint returns 200
- `Makefile` with `make dev`, `make test`, `make build`

**Acceptance criteria:** `make dev` starts a server, browser loads a blank page, `make test` passes.

---

### Phase 2 — Game & Faction Management (Week 2)

**Goal:** User can create and browse games, factions, sub-factions.

**Backend:**
- `POST /games`, `GET /games`
- `POST /games/:id/factions`, `GET /games/:id/factions`
- `POST /factions/:id/subfactions`, `GET /factions/:id/subfactions`
- All return JSON; errors return `{error: "..."}` with appropriate HTTP status

**Frontend:**
- Sidebar or top nav showing game list
- Click game → shows factions
- Inline "add" input: user types, list live-filters existing names; if no match, input becomes a "Create [name]" affordance
- No modals — everything inline, keyboard-friendly

**Tests:**
- API integration tests for all endpoints
- Frontend component tests for live-filter behaviour

---

### Phase 3 — Collection Entry (Week 3)

**Goal:** Rapid miniature entry — the core UX.

**Backend:**
- `POST /collection` — create entry
- `GET /collection?game_id=&faction_id=&status=` — filtered list
- `PATCH /collection/:id` — update
- `DELETE /collection/:id` — remove
- `GET /catalogue/search?q=` — fuzzy name search, returns top 10 matches with pre-filled faction/subfaction

**Frontend — Quick Entry Form:**
- Single-line entry row: `[Name input] [Qty] [Status dropdown] [Add]`
- As user types name: debounced (150ms) search of catalogue; dropdown appears with matches
- Selecting a match pre-fills game/faction/subfaction fields; user can override any field
- Status cycles: Unassembled → Assembled → Painted (keyboard shortcut `Tab` to advance)
- Pressing `Enter` submits and resets form for next entry
- Entire flow operable without leaving the keyboard

**Tests:**
- Catalogue search returns correct ranked results
- Entry creates correct DB row
- UI component: typing triggers search, selection fills fields

---

### Phase 4 — Collection View & Management (Week 4)

**Goal:** Browse, filter, edit, delete the collection.

**Frontend:**
- Table view grouped by game → faction → subfaction
- Columns: Name | Qty | Status | Actions
- Status shown as a coloured pill (Unassembled=grey, Assembled=blue, Painted=green)
- Inline edit: click any cell to edit in place
- Filter bar: game selector, faction selector, status checkboxes
- Counts shown in group headers: e.g. "Space Marines (12 total — 3 painted, 6 assembled, 3 unassembled)"

**Tests:**
- Filter combinations return correct subsets
- Inline edit persists correctly

---

### Phase 5 — Offline-First & Sync (Week 5)

**Goal:** App works without connectivity; syncs when back online.

**Implementation:**
- IndexedDB stores full local collection + pending operations queue
- On mutation: write to IndexedDB first, update UI optimistically, enqueue sync operation
- Background sync loop: every 30s, or on `online` event, flush queue to backend
- Conflict strategy: `updated_at` timestamp wins; server-side conflict log for future review
- Visual indicator: "Synced" / "Pending changes" / "Offline" in status bar

**Backend:**
- `POST /sync` — accepts array of changed records, returns merged state
- Idempotent: re-sending same records is safe

**Tests:**
- Simulate offline: mutations queue correctly
- On reconnect: queue flushes, server state matches

---

### Phase 6 — Dashboard (Week 6)

**Goal:** Visual overview of collection status.

**Backend:**
- `GET /stats` — returns aggregate counts per game/faction/status
- Single efficient SQL query with GROUP BY

**Frontend:**
- Summary cards at top: Total Models | Painted | Assembled | Unassembled
- Progress bar per game showing painted % of total
- Clicking a game drills into faction breakdown
- No charting library — pure CSS progress bars and stat cards
- All numbers derived from `/stats` — no client-side recalculation

**Tests:**
- Stats endpoint returns correct aggregates
- Dashboard renders correctly with mixed data

---

## Non-Functional Requirements

**Performance:**
- Catalogue search must return in <50ms (SQLite FTS or indexed LIKE)
- Page interactions must feel instant (<16ms for UI updates)
- WASM bundle target: <500KB gzipped

**Code quality:**
- `clippy` must pass with no warnings (`-D warnings` in CI)
- `cargo test` must pass before any merge
- No `unwrap()` in non-test code — use `?` and proper error types
- All public API functions documented with doc comments

**Footprint:**
- Zero npm dependencies in the final app (Leptos/trunk handles WASM)
- No ORM — raw `sqlx` queries only
- Single deployable: Axum binary serves both API and frontend static assets

**Accessibility:**
- All form controls keyboard navigable
- Status pills have text labels, not colour-only
- Sufficient contrast ratios on all text

---

## API Conventions

- All endpoints: `Content-Type: application/json`
- Errors: `{ "error": "human readable message" }` + appropriate HTTP status
- IDs: integer (SQLite rowid)
- Timestamps: Unix milliseconds (i64)
- Pagination: `?limit=50&offset=0` where needed

---

## Project Structure

```
miniature-tracker/
├── Cargo.toml               # workspace
├── Makefile
├── crates/
│   ├── api/                 # Axum server, routes, handlers
│   │   └── src/
│   ├── app/                 # Leptos frontend
│   │   ├── src/
│   │   └── index.html
│   └── db/                  # sqlx queries, migrations, models
│       ├── src/
│       └── migrations/
├── tests/                   # integration tests
└── .github/
    └── workflows/ci.yml
```

---

## Out of Scope (for now)

- User authentication / multi-user support
- Image uploads for individual models
- Import from external sources (BattleScribe, etc.)
- Mobile app
- Cloud hosting / deployment pipeline

These are explicitly deferred — design decisions should not preclude them, but no code is written for them yet.

---

## Definition of Done (per phase)

A phase is done when:
1. All listed deliverables exist and work
2. `make test` passes with >80% line coverage on new code
3. `cargo clippy -- -D warnings` passes
4. I (the user) have reviewed and signed off after a demo
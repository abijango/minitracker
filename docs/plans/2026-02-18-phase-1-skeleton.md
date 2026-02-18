# Phase 1 — Skeleton Implementation Plan

> **For Claude:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement this plan task-by-task.

**Goal:** Stand up a runnable Cargo workspace with three crates (db, api, app), a passing health endpoint, clean SQLite migrations, a Leptos blank page served by Axum, and `make test` passing.

**Architecture:** Cargo workspace with `default-members = [api, db]` so native builds skip the WASM-only `app` crate. The `db` crate owns SQLite via sqlx; `api` imports `db` and serves both REST and static assets; `app` is compiled to WASM by `trunk` and served as static files from `crates/app/dist/`.

**Tech Stack:** Rust 1.93, Axum 0.8, sqlx 0.8 (SQLite, runtime-tokio), Leptos 0.7 (CSR), trunk, wasm32-unknown-unknown target.

---

## Task 1: Install prerequisites

**Files:** none (system setup)

**Step 1: Add wasm32 target**

```bash
rustup target add wasm32-unknown-unknown
```

Expected: `info: component 'rust-std' for target 'wasm32-unknown-unknown' installed`

**Step 2: Install trunk**

```bash
cargo install trunk
```

Expected: `Installed package 'trunk'`
(Takes a few minutes; skip if already present.)

**Step 3: Verify**

```bash
trunk --version
rustup target list --installed | grep wasm32
```

Expected: trunk version printed; `wasm32-unknown-unknown` listed.

---

## Task 2: Cargo workspace scaffold

**Files:**
- Create: `Cargo.toml` (workspace root)
- Create: `crates/db/Cargo.toml`
- Create: `crates/db/src/lib.rs`
- Create: `crates/api/Cargo.toml`
- Create: `crates/api/src/lib.rs`
- Create: `crates/api/src/main.rs`
- Create: `crates/app/Cargo.toml`
- Create: `crates/app/src/main.rs`
- Create: `crates/app/index.html`

**Step 1: Create workspace Cargo.toml**

```toml
# Cargo.toml
[workspace]
members  = ["crates/api", "crates/app", "crates/db"]
# app targets wasm32; exclude from default native builds/tests
default-members = ["crates/api", "crates/db"]
resolver = "2"
```

**Step 2: Create db crate Cargo.toml**

```toml
# crates/db/Cargo.toml
[package]
name    = "db"
version = "0.1.0"
edition = "2021"

[dependencies]
sqlx = { version = "0.8", features = ["sqlite", "runtime-tokio", "macros", "migrate"] }
tokio = { version = "1", features = ["full"] }
```

**Step 3: Create placeholder db/src/lib.rs**

```rust
// crates/db/src/lib.rs
pub type DbPool = sqlx::SqlitePool;

/// Open (or create) a SQLite database and return a connection pool.
pub async fn connect(database_url: &str) -> Result<DbPool, sqlx::Error> {
    sqlx::SqlitePool::connect(database_url).await
}
```

**Step 4: Create api crate Cargo.toml**

```toml
# crates/api/Cargo.toml
[package]
name    = "api"
version = "0.1.0"
edition = "2021"

[dependencies]
axum        = "0.8"
tokio       = { version = "1", features = ["full"] }
tower-http  = { version = "0.6", features = ["fs"] }
db          = { path = "../db" }

[dev-dependencies]
tower = { version = "0.5", features = ["util"] }
```

**Step 5: Create api/src/lib.rs (router + health handler)**

```rust
// crates/api/src/lib.rs
use axum::{routing::get, Router};
use tower_http::services::ServeDir;

pub fn create_router(dist_dir: &str) -> Router {
    Router::new()
        .route("/health", get(health))
        .nest_service("/", ServeDir::new(dist_dir))
}

async fn health() -> &'static str {
    "ok"
}
```

**Step 6: Create api/src/main.rs**

```rust
// crates/api/src/main.rs
use tokio::net::TcpListener;

#[tokio::main]
async fn main() {
    let app = api::create_router("crates/app/dist");
    let listener = TcpListener::bind("0.0.0.0:3000").await.unwrap();
    println!("Listening on http://0.0.0.0:3000");
    axum::serve(listener, app).await.unwrap();
}
```

**Step 7: Create app crate Cargo.toml**

```toml
# crates/app/Cargo.toml
[package]
name    = "app"
version = "0.1.0"
edition = "2021"

[lib]
crate-type = ["cdylib", "rlib"]

[dependencies]
leptos = { version = "0.7", features = ["csr"] }
```

**Step 8: Create app/src/main.rs**

```rust
// crates/app/src/main.rs
use leptos::prelude::*;

fn main() {
    leptos::mount::mount_to_body(App);
}

#[component]
fn App() -> impl IntoView {
    view! { <h1>"Mini Tracker"</h1> }
}
```

**Step 9: Create app/index.html**

```html
<!DOCTYPE html>
<html lang="en">
  <head>
    <meta charset="utf-8" />
    <meta name="viewport" content="width=device-width, initial-scale=1" />
    <title>Mini Tracker</title>
  </head>
  <body></body>
</html>
```

**Step 10: Verify workspace compiles (native only)**

```bash
cargo check --workspace
```

Expected: no errors (app crate may warn about wasm-only items; that's fine since it's not in default-members).

---

## Task 3: SQLite migration

**Files:**
- Create: `crates/db/migrations/0001_initial.sql`

**Step 1: Write the failing migration test**

Add to `crates/db/src/lib.rs`:

```rust
#[cfg(test)]
mod tests {
    #[tokio::test]
    async fn migrations_run_cleanly() {
        let pool = sqlx::SqlitePool::connect("sqlite::memory:")
            .await
            .expect("failed to open in-memory SQLite");
        sqlx::migrate!("./migrations")
            .run(&pool)
            .await
            .expect("migrations failed");
    }
}
```

**Step 2: Run to confirm it fails (no migrations directory yet)**

```bash
cargo test -p db migrations_run_cleanly -- --nocapture
```

Expected: compile error or panic — `migrations` directory does not exist.

**Step 3: Create the migrations directory and initial SQL**

```sql
-- crates/db/migrations/0001_initial.sql

CREATE TABLE games (
    id         INTEGER PRIMARY KEY,
    name       TEXT    NOT NULL UNIQUE,
    created_at INTEGER NOT NULL
);

CREATE TABLE factions (
    id      INTEGER PRIMARY KEY,
    game_id INTEGER NOT NULL REFERENCES games(id),
    name    TEXT    NOT NULL,
    UNIQUE(game_id, name)
);

CREATE TABLE subfactions (
    id         INTEGER PRIMARY KEY,
    faction_id INTEGER NOT NULL REFERENCES factions(id),
    name       TEXT    NOT NULL,
    UNIQUE(faction_id, name)
);

CREATE TABLE miniature_catalogue (
    id            INTEGER PRIMARY KEY,
    name          TEXT    NOT NULL,
    faction_id    INTEGER REFERENCES factions(id),
    subfaction_id INTEGER REFERENCES subfactions(id)
);

CREATE TABLE collection (
    id            INTEGER PRIMARY KEY,
    catalogue_id  INTEGER REFERENCES miniature_catalogue(id),
    custom_name   TEXT,
    quantity      INTEGER NOT NULL DEFAULT 1,
    status        TEXT    NOT NULL CHECK(status IN ('unassembled','assembled','painted')),
    game_id       INTEGER REFERENCES games(id),
    faction_id    INTEGER REFERENCES factions(id),
    subfaction_id INTEGER REFERENCES subfactions(id),
    notes         TEXT,
    updated_at    INTEGER NOT NULL,
    synced_at     INTEGER
);

CREATE INDEX idx_collection_status  ON collection(status);
CREATE INDEX idx_collection_faction ON collection(faction_id);
CREATE INDEX idx_miniature_catalogue_name ON miniature_catalogue(name);
```

**Step 4: Run test again — should pass**

```bash
cargo test -p db migrations_run_cleanly -- --nocapture
```

Expected: `test tests::migrations_run_cleanly ... ok`

**Step 5: Commit**

```bash
git add crates/db
git commit -m "feat(db): add sqlx crate with SQLite migrations"
```

---

## Task 4: Health endpoint test

**Files:**
- Modify: `crates/api/src/lib.rs`

**Step 1: Write the failing health test**

Add a `#[cfg(test)]` block to `crates/api/src/lib.rs`:

```rust
#[cfg(test)]
mod tests {
    use super::*;
    use axum::{
        body::Body,
        http::{Request, StatusCode},
    };
    use tower::ServiceExt; // for .oneshot()

    #[tokio::test]
    async fn health_returns_200() {
        let app = create_router("nonexistent_dist");
        let response = app
            .oneshot(
                Request::builder()
                    .uri("/health")
                    .body(Body::empty())
                    .unwrap(),
            )
            .await
            .unwrap();
        assert_eq!(response.status(), StatusCode::OK);
    }
}
```

**Step 2: Run to confirm it fails**

```bash
cargo test -p api health_returns_200 -- --nocapture
```

Expected: compile error — `tower::ServiceExt` not imported, or test not yet compiling.

**Step 3: Ensure `create_router` is already in lib.rs**

It was written in Task 2 Step 5. No changes needed. Re-run:

```bash
cargo test -p api health_returns_200 -- --nocapture
```

Expected: `test tests::health_returns_200 ... ok`

**Step 4: Commit**

```bash
git add crates/api
git commit -m "feat(api): add Axum server with /health endpoint"
```

---

## Task 5: Makefile

**Files:**
- Create: `Makefile`

**Step 1: Write the Makefile**

```makefile
.PHONY: dev test build build-frontend

# Run the API server (requires build-frontend first for the blank page to load)
dev: build-frontend
	cargo run -p api

# Run all tests (excludes the wasm-only app crate)
test:
	cargo test --workspace

# Full production build
build: build-frontend
	cargo build --release -p api

# Compile the Leptos frontend to WASM via trunk
build-frontend:
	cd crates/app && trunk build
```

**Step 2: Verify `make test` passes**

```bash
make test
```

Expected: both `db` and `api` test suites pass, no failures.

---

## Task 6: GitHub Actions CI skeleton

**Files:**
- Create: `.github/workflows/ci.yml`

**Step 1: Write the CI workflow**

```yaml
# .github/workflows/ci.yml
name: CI

on:
  push:
    branches: [main]
  pull_request:

jobs:
  test:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      - uses: dtolnay/rust-toolchain@stable
      - name: Run tests
        run: cargo test --workspace
      - name: Clippy
        run: cargo clippy --workspace -- -D warnings
```

**Step 2: Commit everything**

```bash
git add Makefile .github
git commit -m "chore: add Makefile and CI workflow"
```

---

## Task 7: Final verification

**Step 1: Run full test suite**

```bash
make test
```

Expected output (abridged):
```
running 1 test
test tests::migrations_run_cleanly ... ok

running 1 test
test tests::health_returns_200 ... ok

test result: ok. 2 passed; 0 failed
```

**Step 2: Verify clippy is clean**

```bash
cargo clippy --workspace -- -D warnings
```

Expected: no warnings.

**Step 3: Smoke-test the dev server**

```bash
make build-frontend   # builds crates/app/dist/
cargo run -p api &
sleep 2
curl -s http://localhost:3000/health
# Expected: ok
kill %1
```

**Step 4: Final commit**

```bash
git add -A
git commit -m "chore: Phase 1 skeleton complete — health endpoint, migrations, Leptos blank page"
```

---

## Phase 1 Acceptance Criteria Checklist

- [ ] `make test` passes with zero failures
- [ ] `cargo clippy --workspace -- -D warnings` is clean
- [ ] `GET /health` returns 200 `ok`
- [ ] `make dev` starts server, browser shows blank Mini Tracker page
- [ ] SQLite in-memory migration test passes
- [ ] No `unwrap()` in non-test production code (main.rs server startup excluded per convention)

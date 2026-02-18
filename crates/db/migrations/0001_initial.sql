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

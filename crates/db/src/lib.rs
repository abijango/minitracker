// crates/db/src/lib.rs
pub type DbPool = sqlx::SqlitePool;

/// Open (or create) a SQLite database and return a connection pool.
pub async fn connect(database_url: &str) -> Result<DbPool, sqlx::Error> {
    sqlx::SqlitePool::connect(database_url).await
}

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

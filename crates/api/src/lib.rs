// crates/api/src/lib.rs
use axum::{routing::get, Router};
use tower_http::services::ServeDir;

pub fn create_router(dist_dir: &str) -> Router {
    Router::new()
        .route("/health", get(health))
        .fallback_service(ServeDir::new(dist_dir))
}

async fn health() -> &'static str {
    "ok"
}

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

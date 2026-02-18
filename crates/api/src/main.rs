// crates/api/src/main.rs
use tokio::net::TcpListener;

#[tokio::main]
async fn main() {
    let app = api::create_router("crates/app/dist");
    let listener = TcpListener::bind("0.0.0.0:3000").await.unwrap();
    println!("Listening on http://0.0.0.0:3000");
    axum::serve(listener, app).await.unwrap();
}

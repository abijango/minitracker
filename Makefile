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

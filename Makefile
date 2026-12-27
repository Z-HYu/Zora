# Zora Project automation Makefile

AGENT_ROOT = agent
RUST_ROOT = native
DART_ROOT = client

BUN = $(shell which bun || echo bun)
CARGO = $(shell which cargo || echo $(HOME)/.cargo/bin/cargo)
FLUTTER = $(shell which flutter || echo /opt/homebrew/bin/flutter)
DART = $(shell which dart || echo /opt/homebrew/bin/dart)
FRB_CODEGEN = $(shell which flutter_rust_bridge_codegen || echo $(HOME)/.cargo/bin/flutter_rust_bridge_codegen)

# Ensure Flutter and Cargo bin directories are in PATH for tools invoked by codegen
export PATH := $(PATH):$(dir $(FLUTTER)):$(dir $(CARGO)):/opt/homebrew/bin:$(HOME)/.bun/bin


.PHONY: all check-env check-agent-env check-flutter-env dev-agent dev lint test test-agent test-rust test-dart format format-agent format-rust format-dart clean run build-rust generate i18n check-i18n

all: test

DEVICE ?=
run: check-flutter-env
	cd $(DART_ROOT) && $(FLUTTER) run $(if $(DEVICE),-d $(DEVICE),)

dev: check-agent-env check-flutter-env
	cd $(AGENT_ROOT) && $(BUN) dev.ts "$(abspath $(DART_ROOT))" "$(FLUTTER)" run $(if $(DEVICE),-d $(DEVICE),)

dev-agent: check-agent-env
	cd $(AGENT_ROOT) && $(BUN) run dev

build-rust:
	@echo "Compiling Rust core in release mode..."
	cd $(RUST_ROOT) && $(CARGO) build --release --locked


check-env:
	@echo "Checking developer environment tools..."
	@$(CARGO) --version > /dev/null || (echo "cargo not found. Please install Rust." && exit 1)
	@$(FLUTTER) --version > /dev/null || (echo "flutter not found. Please install Flutter." && exit 1)
	@$(FRB_CODEGEN) --version > /dev/null || (echo "flutter_rust_bridge_codegen not found. Please run: cargo install flutter_rust_bridge_codegen" && exit 1)

check-agent-env:
	@echo "Checking Bun agent runtime tools..."
	@$(BUN) --version > /dev/null || (echo "bun not found. Please install Bun." && exit 1)

check-flutter-env:
	@echo "Checking Flutter tools..."
	@$(FLUTTER) --version > /dev/null || (echo "flutter not found. Please install Flutter." && exit 1)

# Resolve crate metadata first. The bridge generator otherwise accepts an UNKNOWN library name.
generate: check-env check-agent-env
	@echo "Creating cargokit path bridge..."
	$(BUN) scripts/link_zora_core.ts
	@echo "Generating Flutter <-> Rust FFI bindings..."
	$(CARGO) metadata --locked --format-version 1 --manifest-path $(RUST_ROOT)/Cargo.toml > /dev/null
	cd $(DART_ROOT) && $(FRB_CODEGEN) generate
	$(CARGO) fmt --manifest-path $(RUST_ROOT)/Cargo.toml

lint:
	pnpm lint

i18n: check-agent-env check-flutter-env
	$(BUN) scripts/i18n.ts
	cd i18n && $(FLUTTER) gen-l10n

check-i18n: check-agent-env
	$(BUN) scripts/i18n.ts --check

test: test-agent test-dart test-rust

test-agent: check-i18n
	@echo "Running Bun/TypeScript agent tests..."
	cd $(AGENT_ROOT) && $(BUN) test
	$(BUN) test packages/plugin-sdk i18n/runtime

test-rust:
	@echo "Running Rust core unit tests..."
	cd $(RUST_ROOT) && $(CARGO) test --locked

test-dart: check-flutter-env
	@echo "Running Flutter Dart tests..."
	cd i18n && $(FLUTTER) test
	cd packages/web_host && $(FLUTTER) test
	cd $(DART_ROOT) && $(FLUTTER) test

format: format-agent format-dart

format-agent:
	@echo "Formatting Bun/TypeScript agent code..."
	pnpm exec prettier --write "$(AGENT_ROOT)/**/*.{js,mjs,cjs,jsx,ts,mts,cts,tsx}"

format-rust: check-env
	@echo "Formatting Rust code..."
	cd $(RUST_ROOT) && $(CARGO) fmt

format-dart: check-flutter-env
	@echo "Formatting Dart code..."
	$(DART) format $(DART_ROOT) packages/web_host i18n/lib/i18n.dart i18n/test

clean:
	@echo "Cleaning build artifacts..."
	rm -rf node_modules
	cd $(AGENT_ROOT) && rm -rf node_modules
	cd $(RUST_ROOT) && $(CARGO) clean
	cd $(DART_ROOT) && $(FLUTTER) clean

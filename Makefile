# Zora Project automation Makefile

AGENT_ROOT = core/zora_agent
RUST_ROOT = core/zora_core
DART_ROOT = apps/zora_flutter

BUN = $(shell which bun || echo bun)
CARGO = $(shell which cargo || echo $(HOME)/.cargo/bin/cargo)
FLUTTER = $(shell which flutter || echo /opt/homebrew/bin/flutter)
DART = $(shell which dart || echo /opt/homebrew/bin/dart)
FRB_CODEGEN = $(shell which flutter_rust_bridge_codegen || echo $(HOME)/.cargo/bin/flutter_rust_bridge_codegen)

# Ensure Flutter and Cargo bin directories are in PATH for tools invoked by codegen
export PATH := $(PATH):$(dir $(FLUTTER)):$(dir $(CARGO)):/opt/homebrew/bin:$(HOME)/.bun/bin


.PHONY: all check-env check-agent-env check-flutter-env dev-agent dev test test-agent test-rust test-dart format format-agent format-rust format-dart clean run build-rust generate

all: test

DEVICE ?=
run: check-flutter-env
	cd $(DART_ROOT) && $(FLUTTER) run $(if $(DEVICE),-d $(DEVICE),)

dev: check-agent-env check-flutter-env
	@echo "Starting Zora Agent Runtime and Flutter App..."
	cd $(AGENT_ROOT) && $(BUN) run dev & cd $(DART_ROOT) && $(FLUTTER) run $(if $(DEVICE),-d $(DEVICE),)

dev-agent: check-agent-env
	cd $(AGENT_ROOT) && $(BUN) run dev

build-rust: check-env
	@echo "Compiling Rust core in release mode..."
	cd $(RUST_ROOT) && $(CARGO) build --release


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

generate: check-env
	@echo "Creating cargokit path bridge..."
	@rm -f apps/zora_flutter/rust_builder/zora_core_link
	@ln -s $(shell pwd)/core/zora_core apps/zora_flutter/rust_builder/zora_core_link
	@echo "Generating Flutter <-> Rust FFI bindings..."
	$(FRB_CODEGEN) generate \
		--rust-root $(RUST_ROOT) \
		--rust-input crate::api \
		--dart-output $(DART_ROOT)/lib/src/rust

test: test-agent test-dart

test-agent: check-agent-env
	@echo "Running Bun/TypeScript agent tests..."
	cd $(AGENT_ROOT) && $(BUN) test

test-rust: check-env
	@echo "Running Rust core unit tests..."
	cd $(RUST_ROOT) && $(CARGO) test

test-dart: check-flutter-env
	@echo "Running Flutter Dart tests..."
	cd $(DART_ROOT) && $(FLUTTER) test

format: format-agent format-dart

format-agent: check-agent-env
	@echo "Formatting Bun/TypeScript agent code..."
	cd $(AGENT_ROOT) && $(BUN) run format

format-rust: check-env
	@echo "Formatting Rust code..."
	cd $(RUST_ROOT) && $(CARGO) fmt

format-dart: check-flutter-env
	@echo "Formatting Dart code..."
	cd $(DART_ROOT) && $(DART) format .

clean:
	@echo "Cleaning build artifacts..."
	rm -rf node_modules
	cd $(AGENT_ROOT) && rm -rf node_modules
	cd $(RUST_ROOT) && $(CARGO) clean
	cd $(DART_ROOT) && $(FLUTTER) clean
	rm -f apps/zora_flutter/rust_builder/zora_core_link

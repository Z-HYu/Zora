# Zora Project automation Makefile

RUST_ROOT = core/zora_core
DART_ROOT = apps/zora_flutter

CARGO = $(shell which cargo || echo $(HOME)/.cargo/bin/cargo)
FLUTTER = $(shell which flutter || echo /opt/homebrew/bin/flutter)
DART = $(shell which dart || echo /opt/homebrew/bin/dart)
FRB_CODEGEN = $(shell which flutter_rust_bridge_codegen || echo $(HOME)/.cargo/bin/flutter_rust_bridge_codegen)

# Ensure Flutter and Cargo bin directories are in PATH for tools invoked by codegen
export PATH := $(PATH):$(dir $(FLUTTER)):$(dir $(CARGO)):/opt/homebrew/bin


.PHONY: all generate check-env test test-rust test-dart format format-rust format-dart clean run build-rust

all: generate build-rust test

DEVICE ?=
run: generate build-rust
	cd $(DART_ROOT) && $(FLUTTER) run $(if $(DEVICE),-d $(DEVICE),)

build-rust: check-env
	@echo "Compiling Rust core in release mode..."
	cd $(RUST_ROOT) && $(CARGO) build --release



check-env:
	@echo "Checking developer environment tools..."
	@$(CARGO) --version > /dev/null || (echo "cargo not found. Please install Rust." && exit 1)
	@$(FLUTTER) --version > /dev/null || (echo "flutter not found. Please install Flutter." && exit 1)
	@$(FRB_CODEGEN) --version > /dev/null || (echo "flutter_rust_bridge_codegen not found. Please run: cargo install flutter_rust_bridge_codegen" && exit 1)

generate: check-env
	@echo "Creating cargokit path bridge..."
	@rm -f apps/zora_flutter/rust_builder/zora_core_link
	@ln -s $(shell pwd)/core/zora_core apps/zora_flutter/rust_builder/zora_core_link
	@echo "Generating Flutter <-> Rust FFI bindings..."
	$(FRB_CODEGEN) generate \
		--rust-root $(RUST_ROOT) \
		--rust-input crate::api \
		--dart-output $(DART_ROOT)/lib/src/rust

test: test-rust test-dart

test-rust: check-env
	@echo "Running Rust core unit tests..."
	cd $(RUST_ROOT) && $(CARGO) test

test-dart: check-env
	@echo "Running Flutter Dart tests..."
	cd $(DART_ROOT) && $(FLUTTER) test

format: format-rust format-dart

format-rust: check-env
	@echo "Formatting Rust code..."
	cd $(RUST_ROOT) && $(CARGO) fmt

format-dart: check-env
	@echo "Formatting Dart code..."
	cd $(DART_ROOT) && $(DART) format .

clean:
	@echo "Cleaning build artifacts..."
	cd $(RUST_ROOT) && $(CARGO) clean
	cd $(DART_ROOT) && $(FLUTTER) clean
	rm -f apps/zora_flutter/rust_builder/zora_core_link

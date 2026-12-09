# Lab: Sovereign Local LLM Economics and Quantization Contracts

**Estimated time:** 5 minutes

## Goal

Fix the local-inference break-even and idle-GPU waste calculations in `starter/src/lib.rs` (a self-contained stdlib-only crate modeled on `crates/ch1-sovereign`) so every contract test in `starter/tests/contracts.rs` passes.

## Starter Failure

Run the verification script before editing:

```sh
./check.sh
```

It fails because:
1. `Inputs::breakeven_mtok` returns `Some(inf)` when electricity cost per million tokens equals the hosted API price, and `Some(negative)` when it strictly exceeds the hosted API price, instead of `None`.
2. `Inputs::idle_waste_usd` charges for busy hours per day rather than unused (idle) hours per day, and does not clamp utilization above 24 hours/day.

## Steps

1. Inspect the failing contract tests in `starter/tests/contracts.rs` (do not edit `starter/Cargo.toml` or `starter/tests/contracts.rs`; `./check.sh` verifies their SHA-256 digests before grading).
2. In `starter/src/lib.rs`:
   - Update `Inputs::breakeven_mtok` so it returns `None` whenever local energy cost per million tokens meets or exceeds the hosted API price (non-positive savings margin).
   - Update `Inputs::idle_waste_usd` so it prices unused GPU hours per day across a 30-day month, clamped so full or over-committed utilization never produces negative waste.
3. Run `cd starter && cargo test --offline` to confirm all 8 contract tests pass.

## Verification

Run the lab check from the lab directory (or `sh lab/check.sh` from the repo root):

```sh
./check.sh
```

Success prints `LAB OK` with 8 passing contract tests and exits `0`. (Maintainers running from a full repository checkout where `lab/solution/` exists can also run `sh lab/check.sh --self-test`; the learner container intentionally omits `solution/`.)

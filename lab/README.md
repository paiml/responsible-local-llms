# Lab: Sovereign Local LLM Economics and Quantization Contracts

**Estimated time:** 5 minutes

## Goal

Fix the local-inference break-even and idle-GPU waste calculations in `starter/src/lib.rs` (modeled on `crates/ch1-sovereign`) so every provable contract obligation in `starter/tests/contracts.rs` passes.

## Starter Failure

Run the verification script before editing:

```sh
./check.sh
```

It fails because:
1. `Inputs::breakeven_mtok` returns `Some(negative)` instead of `None` when electricity cost per million tokens meets or exceeds the hosted API price.
2. `Inputs::idle_waste_usd` charges for `busy_hours_per_day` instead of idle hours (`24.0 - busy_hours_per_day`).

## Steps

1. Inspect the failing contract tests in `starter/tests/contracts.rs`.
2. In `starter/src/lib.rs`:
   - Guard `Inputs::breakeven_mtok` with `margin > 0.0` so non-positive margins return `None`.
   - Fix `Inputs::idle_waste_usd` to compute `self.rented_gpu_usd_per_hour * (24.0 - self.busy_hours_per_day).max(0.0) * 30.0`.
3. Run `cd starter && cargo test --offline` to confirm all 8 contract tests pass.

## Verification

Run the lab check from the lab directory (or `sh lab/check.sh` from the repo root):

```sh
./check.sh
```

Success prints `LAB OK` with 8 passing contract tests and exits `0`.

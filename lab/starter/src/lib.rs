//! C6 lab starter: sovereign local LLM economics & quantization sizing.
//! Modeled on `crates/ch1-sovereign/src/{economics.rs, quantize.rs}`.
//!
//! Intentionally buggy starter:
//! 1. `breakeven_mtok` returns `Some(...)` even when local energy cost meets or exceeds hosted price.
//! 2. `idle_waste_usd` prices busy hours instead of non-negative idle hours.

/// Bits per weight of the GGUF quantization levels compared in Chapter 1.
pub const LEVELS: [(&str, f64); 3] = [("q4_k_m", 4.85), ("q8_0", 8.5), ("f16", 16.0)];

/// Parameter count of the reference small model (0.6B).
pub const PARAMS: f64 = 0.6e9;

/// Inputs to the local-vs-hosted inference cost model (all prices in USD).
#[derive(Debug, Clone)]
pub struct Inputs {
    pub hardware_usd: f64,
    pub lifetime_months: f64,
    pub watts: f64,
    pub kwh_usd: f64,
    pub hosted_usd_per_mtok: f64,
    pub tokens_per_second: f64,
    pub rented_gpu_usd_per_hour: f64,
    pub busy_hours_per_day: f64,
}

impl Inputs {
    /// Fixed monthly hardware amortization.
    pub fn fixed_monthly_usd(&self) -> f64 {
        self.hardware_usd / self.lifetime_months
    }

    /// Electricity cost per million generated tokens.
    pub fn energy_usd_per_mtok(&self) -> f64 {
        let seconds = 1e6 / self.tokens_per_second;
        self.watts * seconds / 3.6e6 * self.kwh_usd
    }

    /// Total monthly local cost at `mtok_per_month` million tokens.
    pub fn local_cost(&self, mtok_per_month: f64) -> f64 {
        self.fixed_monthly_usd() + self.energy_usd_per_mtok() * mtok_per_month
    }

    /// Total monthly hosted API cost at `mtok_per_month` million tokens.
    pub fn hosted_cost(&self, mtok_per_month: f64) -> f64 {
        self.hosted_usd_per_mtok * mtok_per_month
    }

    /// Monthly volume (million tokens) where local matches hosted cost.
    /// BUG: returns `Some(inf)` at equality and `Some(negative)` when energy exceeds hosted price.
    pub fn breakeven_mtok(&self) -> Option<f64> {
        let margin = self.hosted_usd_per_mtok - self.energy_usd_per_mtok();
        Some(self.fixed_monthly_usd() / margin)
    }

    /// Monthly spend wasted on idle rented GPU hours.
    /// BUG: prices busy hours instead of non-negative idle hours.
    pub fn idle_waste_usd(&self) -> f64 {
        self.rented_gpu_usd_per_hour * self.busy_hours_per_day * 30.0
    }

    /// Provable contract check matching `contracts/local-economics-breakeven-v1.yaml`.
    pub fn contract_holds(&self) -> bool {
        match self.breakeven_mtok() {
            None => [1.0, 1e6]
                .iter()
                .all(|&v| self.hosted_cost(v) < self.local_cost(v)),
            Some(m) => {
                m > 0.0
                    && (self.local_cost(m) - self.hosted_cost(m)).abs() < 1e-6
                    && self.hosted_cost(m * 0.5) < self.local_cost(m * 0.5)
                    && self.local_cost(m * 2.0) < self.hosted_cost(m * 2.0)
            }
        }
    }
}

/// Model size in bytes for `params` parameters at `bits_per_weight`.
pub fn size_bytes(params: f64, bits_per_weight: f64) -> f64 {
    params * bits_per_weight / 8.0
}

/// Human-readable GiB label matching `crates/ch1-sovereign/src/quantize.rs`.
pub fn gib_label(bytes: f64) -> String {
    format!("{:.2} GiB", bytes / (1u64 << 30) as f64)
}

/// Strictly increasing model size across quantization levels (`q4_k_m < q8_0 < f16`).
pub fn quantization_monotone(params: f64) -> bool {
    let sizes: Vec<f64> = LEVELS
        .iter()
        .map(|&(_, bpw)| size_bytes(params, bpw))
        .collect();
    sizes.windows(2).all(|w| w[0] < w[1])
}

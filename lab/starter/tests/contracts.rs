use sovereign_lab::{gib_label, quantization_monotone, size_bytes, Inputs, LEVELS, PARAMS};

fn workstation() -> Inputs {
    Inputs {
        hardware_usd: 3600.0,
        lifetime_months: 36.0,
        watts: 300.0,
        kwh_usd: 0.15,
        hosted_usd_per_mtok: 2.0,
        tokens_per_second: 100.0,
        rented_gpu_usd_per_hour: 1.50,
        busy_hours_per_day: 4.0,
    }
}

#[test]
fn breakeven_equalizes_local_and_hosted_cost() {
    let inp = workstation();
    let m = inp.breakeven_mtok().expect("workstation has break-even");
    assert!(m > 0.0);
    assert!((inp.local_cost(m) - inp.hosted_cost(m)).abs() < 1e-6);
    assert!(inp.contract_holds());
}

#[test]
fn hosted_wins_below_breakeven_and_local_wins_above() {
    let inp = workstation();
    let m = inp.breakeven_mtok().expect("workstation has break-even");
    assert!(inp.hosted_cost(m * 0.5) < inp.local_cost(m * 0.5));
    assert!(inp.local_cost(m * 2.0) < inp.hosted_cost(m * 2.0));
}

#[test]
fn no_breakeven_when_energy_exceeds_hosted_price() {
    let slow = Inputs {
        tokens_per_second: 0.5,
        hosted_usd_per_mtok: 0.05,
        ..workstation()
    };
    assert!(slow.energy_usd_per_mtok() > slow.hosted_usd_per_mtok);
    assert_eq!(slow.breakeven_mtok(), None);
    assert!(slow.contract_holds());
}

#[test]
fn no_breakeven_when_energy_equals_hosted_price() {
    let mut exact = workstation();
    exact.hosted_usd_per_mtok = exact.energy_usd_per_mtok();
    assert_eq!(exact.breakeven_mtok(), None);
    assert!(exact.contract_holds());
}

#[test]
fn idle_waste_counts_unused_gpu_hours_only() {
    let inp = workstation();
    // 24 - 4 = 20 idle hours/day * $1.50/hr * 30 days = $900.00
    assert!((inp.idle_waste_usd() - 900.0).abs() < 1e-6);
}

#[test]
fn idle_waste_is_zero_at_full_utilization_and_never_negative() {
    let full = Inputs {
        busy_hours_per_day: 24.0,
        ..workstation()
    };
    assert!((full.idle_waste_usd() - 0.0).abs() < 1e-9);
    let over = Inputs {
        busy_hours_per_day: 26.0,
        ..workstation()
    };
    assert!(over.idle_waste_usd() >= 0.0);
}

#[test]
fn quantization_sizes_strictly_monotone() {
    assert!(quantization_monotone(PARAMS));
    assert_eq!(LEVELS.len(), 3);
}

#[test]
fn q4_k_m_gib_label_matches_course_reference() {
    let bytes = size_bytes(PARAMS, LEVELS[0].1);
    assert_eq!(gib_label(bytes), "0.34 GiB");
}

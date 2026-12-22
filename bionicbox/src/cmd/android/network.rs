//! The kernel's network left as Linux has it once Android is stopped, for
//! whatever network its owner then uses, a cable's or Wi-Fi's. netd ends with
//! the stop, and what it had set in the kernel stays (measured 2026-12-22,
//! Android 14):
//!
//! - Its routing rules, their priorities 10000 to 32000 on every Android from
//!   7 to 16 (read in AOSP's RouteController), the last refusing whatever
//!   came so far: a route in the main table is never asked. They go, and
//!   Linux's own come back, main and, for IPv4, default. A rule outside that
//!   range is no rule of netd's, a VPN's of the tree's own say, and stays.
//! - accept_ra_rt_table, a setting only Android's kernels have: it sends the
//!   IPv6 routes a router announces to a table for each interface. At 0 they
//!   go to main, as on Linux; and each interface that had another value
//!   starts its IPv6 afresh, or the route it has goes on standing in
//!   Android's table, half an hour on the router tried.
//! - The word that says which of its firewall lists are on. Its programs at
//!   the cgroups work on without it: with the battery saver's list on, a user
//!   number from 10000 up that is not on it reaches nothing. At 0 no list is
//!   on. Android 7 to 9 keep the lists elsewhere; there they stay.
//!
//! Nothing is kept for the start: netd clears every rule when it starts, and
//! Android sets all three anew (measured too).
use super::{plan, say};
use crate::os;
use std::io;
use std::ops::RangeInclusive;

/// netd's priorities.
const NETD: RangeInclusive<u32> = 10000..=32000;
/// Linux's own rules after the first, their priority and table: main for
/// both IP versions, default for IPv4 alone.
const LINUX: [(u32, u8); 2] = [(32766, 254), (32767, 253)];
/// Where the lists' word is and its key: Android 13 on, then 10 to 12 (read
/// in AOSP, 10 to 17).
const LISTS: [(&str, u32); 2] = [("/sys/fs/bpf/netd_shared/map_netd_configuration_map", 0), ("/sys/fs/bpf/map_netd_configuration_map", 1)];

/// The same by hand, for the guide.
pub fn guide() {
    say("[*] then the kernel's network as Linux has it, and Android's firewall lists off; by hand, but for the lists:");
    say("    ip rule del pref N, for each N from 10000 to 32000; ip rule add pref 32766 table main; ip rule add pref 32767 table default");
    say("    the same with ip -6 rule, without default; in each folder of /proc/sys/net/ipv6/conf echo 0 > accept_ra_rt_table, then disable_ipv6 to 1 and back to 0");
}

/// Done once netd is gone; each part said, and one that fails keeps no other
/// from its work, nor the stop.
pub fn as_linux() {
    if plan::state("netd") == "running" {
        say("[!] netd still runs: the kernel's network stays as Android has it, and a network beside Android's will not work");
        return;
    }
    let (mut done, mut not) = (vec![], vec![]);
    for (v6, name) in [(false, "IPv4"), (true, "IPv6")] {
        match rules(v6) {
            Ok(0) => {}
            Ok(n) => done.push(format!("{n} of Android's routing rules out for {name}")),
            Err(e) => not.push(format!("{name}'s routing rules: {e}")),
        }
    }
    match routes_to_main() {
        Ok(0) => {}
        Ok(_) => done.push("a router's IPv6 routes into the main table".to_string()),
        Err(e) => not.push(format!("accept_ra_rt_table: {e}")),
    }
    // in one place or the other, by the version; in none on Android 7 to 9
    match LISTS.iter().map(|(map, key)| os::zero_entry(map, *key)).find(|r| !matches!(r, Err(e) if e.kind() == io::ErrorKind::NotFound)) {
        Some(Ok(())) => done.push("Android's firewall lists off".to_string()),
        Some(Err(e)) => not.push(format!("Android's firewall lists: {e}")),
        None => {}
    }
    if !done.is_empty() { say(&format!("[+] the kernel's network as Linux has it: {}", done.join(", "))); }
    for n in not { say(&format!("[!] the kernel's network, not as Linux has it: {n}")); }
}

/// Linux's rules in where they are missing, then netd's out; how many went,
/// or the first refusal, once every rule was tried.
fn rules(v6: bool) -> io::Result<usize> {
    let all = os::rules(v6)?;
    let own = if v6 { &LINUX[..1] } else { &LINUX[..] };
    let mut first = Ok(());
    for (pref, table) in own.iter().filter(|(p, _)| all.iter().all(|r| r.pref != *p)) { first = first.and(os::add_rule(v6, *pref, *table)); }
    let mut out = 0;
    for r in all.iter().filter(|r| NETD.contains(&r.pref)) {
        match os::drop_rule(r) { Ok(()) => out += 1, Err(e) => first = first.and(Err(e)) }
    }
    first.map(|_| out)
}

/// accept_ra_rt_table at 0 for every interface and those to come; how many
/// had another value. IPv6 starts afresh by the interface's own switch, off
/// and on, its link untouched: Android's addresses and routes of it go, and
/// the kernel asks the router anew once the link is up (measured: the route
/// in main 0.6 s after).
fn routes_to_main() -> io::Result<usize> {
    let value = |f: &str| std::fs::read_to_string(os::sysp(&format!("{}/{f}", os::IPV6))).unwrap_or_default().trim().to_string();
    let mut n = 0;
    for d in std::fs::read_dir(os::sysp(os::IPV6)).into_iter().flatten().flatten() {
        let name = d.file_name().to_string_lossy().into_owned();
        let (table, off) = (format!("{name}/accept_ra_rt_table"), format!("{name}/disable_ipv6"));
        if matches!(value(&table).as_str(), "" | "0") { continue; }
        os::set_ipv6(&table, "0")?;
        n += 1;
        // all and default are no interfaces, and no router speaks on lo
        if !matches!(name.as_str(), "all" | "default" | "lo") && value(&off) == "0" {
            os::set_ipv6(&off, "1")?;
            os::set_ipv6(&off, "0")?;
        }
    }
    Ok(n)
}

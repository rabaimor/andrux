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
//! - The IPv4 address of an interface whose link went with the stop, and the
//!   route to its network, which nothing of Android's is left to take back:
//!   a cable on the same network then reaches nothing, its packets sent to
//!   the dead link, and Tailscale tries without end where with no address it
//!   rests (both measured 2026-12-23). They go, for the interfaces netd's own
//!   rules name alone; an address on a link that stands stays, since nothing
//!   would ask for it anew.
//! - IPv4's default route, in the table of the interface Android had as its
//!   default network, where no rule of Linux's looks: on a cable, whose link
//!   and address outlive the stop, the home network answers and nothing beyond
//!   it does (measured 2027-01-02, Android 18). It goes into main as it is;
//!   over a dead link it stays out. The address is a lease nothing renews
//!   until a network service of the owner's takes the interface over.
//! - accept_ra_rt_table, a setting only Android's kernels have: it sends the
//!   IPv6 routes a router announces to a table for each interface. At 0 they
//!   go to main, as on Linux; and each interface that had another value
//!   starts its IPv6 afresh, or the route it has goes on standing in
//!   Android's table, half an hour on the router tried.
//! - disable_ipv6: Android keeps an interface's IPv6 off until it has joined
//!   a network with it, and one it left that way never gets an address. At 0
//!   it is on, Linux's default.
//! - The word that says which of its firewall lists are on. Its programs at
//!   the cgroups work on without it: with the battery saver's list on, a user
//!   number from 10000 up that is not on it reaches nothing. At 0 no list is
//!   on. Android 7 to 9 keep the lists elsewhere; there they stay.
//!
//! Nothing is kept for the start: netd clears every rule when it starts, and
//! Android sets all of it anew (measured too).
use super::{plan, say};
use crate::os;
use std::collections::BTreeSet;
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
    say("    ip -4 addr flush dev NAME, for each interface those rules name whose /sys/class/net/NAME/carrier is not 1");
    say("    ip route add default via ROUTER dev NAME, as ip route show table N has it, N the table of the rule with fwmark 0x0/0xffff and no uidrange");
    say("    the same with ip -6 rule, without default; in each folder of /proc/sys/net/ipv6/conf echo 0 > accept_ra_rt_table, then disable_ipv6 to 1 and back to 0");
}

/// Done once netd is gone; each part said, and one that fails keeps no other
/// from its work, nor the stop.
pub fn as_linux() {
    if plan::state("netd") == "running" {
        say("[!] netd still runs: the kernel's network stays as Android has it, and a network beside Android's will not work");
        return;
    }
    let (mut done, mut not, mut theirs, mut way) = (vec![], vec![], BTreeSet::new(), None);
    for (v6, name) in [(false, "IPv4"), (true, "IPv6")] {
        match rules(v6, &mut theirs, &mut way) {
            Ok(0) => {}
            Ok(n) => done.push(format!("{n} of Android's routing rules out for {name}")),
            Err(e) => not.push(format!("{name}'s routing rules: {e}")),
        }
    }
    for name in theirs.iter().filter(|n| os::no_link(n)) {
        match os::drop_ipv4(name) {
            Ok(0) => {}
            Ok(_) => done.push(format!("the old address off {name}, which has no link")),
            Err(e) => not.push(format!("{name}'s old address: {e}")),
        }
    }
    match way.map(os::default_to_main) {
        Some(Ok(true)) => done.push("IPv4's default route into the main table".to_string()),
        Some(Err(e)) => not.push(format!("IPv4's default route: {e}")),
        _ => {}
    }
    let (main, on) = ipv6(&mut not);
    if main { done.push("a router's IPv6 routes into the main table".to_string()); }
    if !on.is_empty() { done.push(format!("IPv6 on for {}", on.join(" "))); }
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
/// or the first refusal, once every rule was tried. The interfaces netd's
/// name go into `theirs`, the table of Android's default network for IPv4
/// into `way`.
fn rules(v6: bool, theirs: &mut BTreeSet<String>, way: &mut Option<u32>) -> io::Result<usize> {
    let all = os::rules(v6)?;
    let own = if v6 { &LINUX[..1] } else { &LINUX[..] };
    let mut first = Ok(());
    for (pref, table) in own.iter().filter(|(p, _)| all.iter().all(|r| r.pref != *p)) { first = first.and(os::add_rule(v6, *pref, *table)); }
    let mut out = 0;
    for r in all.iter().filter(|r| NETD.contains(&r.pref)) {
        theirs.extend(r.out.clone());
        if !v6 { *way = way.or(r.default); }
        match os::drop_rule(r) { Ok(()) => out += 1, Err(e) => first = first.and(Err(e)) }
    }
    first.map(|_| out)
}

/// IPv6 as Linux has it for every interface and those to come:
/// accept_ra_rt_table at 0, whether any had another value; and IPv6 on, by
/// name each where it was off. An interface whose table changed starts its
/// IPv6 afresh by its own switch, off and on, its link untouched: Android's
/// addresses and routes of it go, and the kernel asks the router anew once
/// the link is up (measured: the route in main 0.6 s after).
fn ipv6(not: &mut Vec<String>) -> (bool, Vec<String>) {
    let value = |f: &str| std::fs::read_to_string(os::sysp(&format!("{}/{f}", os::IPV6))).unwrap_or_default().trim().to_string();
    let mut names: Vec<String> = std::fs::read_dir(os::sysp(os::IPV6)).into_iter().flatten().flatten().map(|d| d.file_name().to_string_lossy().into_owned()).collect();
    names.sort();
    let (mut main, mut on) = (false, vec![]);
    for name in names {
        let (table, off) = (format!("{name}/accept_ra_rt_table"), format!("{name}/disable_ipv6"));
        let mut set = |file: &str, to: &str| os::set_ipv6(file, to).map_err(|e| not.push(format!("{file}: {e}"))).is_ok();
        let theirs = !matches!(value(&table).as_str(), "" | "0");
        if theirs && !set(&table, "0") { continue; }
        main |= theirs;
        // all's switch is a command to every interface, and no router speaks on lo
        if name == "all" { continue; }
        if value(&off) == "1" { if set(&off, "0") { on.push(name); } continue; }
        if theirs && !matches!(name.as_str(), "default" | "lo") && set(&off, "1") { set(&off, "0"); }
    }
    (main, on)
}

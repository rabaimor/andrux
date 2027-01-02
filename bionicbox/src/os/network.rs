//! What a stop of Android changes in the kernel's network: a routing rule
//! read, taken out or put in, an interface's IPv4 addresses taken out, and a
//! table's IPv4 default route put into main, by sys/netlink.rs, a setting
//! under /proc/sys, and the word of Android's firewall lists, by sys/bpf.rs. The rigs' build keeps the rules as lines of
//! its files rules4 and rules6, as ip rule prints them, the addresses as lines
//! of addr4, INTERFACE ADDRESS, the routes as lines of routes4, TABLE ROUTE,
//! and logs each act.
use std::io;

/// A setting of the kernel's, its file under /proc/sys/net/ipv6/conf.
pub fn set_ipv6(file: &str, value: &str) -> io::Result<()> {
    #[cfg(feature = "rig")]
    super::log(&format!("echo {value} > {file}"));
    std::fs::write(super::sysp(&format!("{IPV6}/{file}")), value)
}
pub const IPV6: &str = "/proc/sys/net/ipv6/conf";

#[cfg(not(feature = "rig"))]
pub use crate::sys::netlink::{add_rule, default_to_main, drop_rule, rules};
/// An interface's IPv4 addresses out; how many went.
#[cfg(not(feature = "rig"))]
pub fn drop_ipv4(name: &str) -> io::Result<usize> {
    let index = std::fs::read_to_string(super::sysp(&format!("{NET}/{name}/ifindex")))?;
    crate::sys::netlink::drop_ipv4(index.trim().parse().map_err(|_| io::ErrorKind::InvalidData)?)
}
/// Whether an interface is there and has no link: its carrier 0, or none to
/// read while it is down.
pub fn no_link(name: &str) -> bool {
    let d = super::sysp(&format!("{NET}/{name}"));
    std::fs::metadata(&d).is_ok() && std::fs::read_to_string(format!("{d}/carrier")).map_or(true, |c| c.trim() == "0")
}
const NET: &str = "/sys/class/net";
/// The entry `key` of the map pinned at `path` made 0.
#[cfg(not(feature = "rig"))]
pub fn zero_entry(path: &str, key: u32) -> io::Result<()> { crate::sys::bpf::zero(path, key) }

#[cfg(feature = "rig")]
pub use stand_in::*;
#[cfg(feature = "rig")]
mod stand_in {
    use super::io;
    use crate::os::{log, rig, sysp};
    use std::fs;

    pub struct Rule { pub pref: u32, pub out: Option<String>, pub default: Option<u32>, v6: bool, line: String }
    fn file(v6: bool) -> String { format!("{}/rules{}", rig(), if v6 { 6 } else { 4 }) }
    fn ip(v6: bool) -> &'static str { if v6 { "ip -6 rule" } else { "ip rule" } }
    fn refused(what: &str) -> io::Result<()> {
        if fs::metadata(format!("{}/{what}", rig())).is_ok() { Err(io::Error::from_raw_os_error(crate::sys::c::EPERM)) } else { Ok(()) }
    }
    pub fn rules(v6: bool) -> io::Result<Vec<Rule>> {
        Ok(fs::read_to_string(file(v6))?.lines().map(|l| Rule { pref: l.split(':').next().and_then(|p| p.parse().ok()).unwrap_or(0), out: l.split(" oif ").nth(1).and_then(|r| r.split(' ').next()).map(|s| s.to_string()), default: l.split(" fwmark 0x0/0xffff iif lo lookup ").nth(1).and_then(|t| t.parse().ok()), v6, line: l.to_string() }).collect())
    }
    pub fn drop_rule(r: &Rule) -> io::Result<()> {
        refused("refuse-rules")?;
        log(&format!("{} del {}", ip(r.v6), r.line));
        let mut gone = false;
        let t = fs::read_to_string(file(r.v6))?;
        let left: String = t.lines().filter(|l| gone || *l != r.line || { gone = true; false }).map(|l| format!("{l}\n")).collect();
        fs::write(file(r.v6), left)
    }
    pub fn add_rule(v6: bool, pref: u32, table: u8) -> io::Result<()> {
        refused("refuse-rules")?;
        log(&format!("{} add pref {pref} table {table}", ip(v6)));
        fs::write(file(v6), fs::read_to_string(file(v6))? + &format!("{pref}:\tfrom all lookup {table}\n"))
    }
    pub fn drop_ipv4(name: &str) -> io::Result<usize> {
        let f = format!("{}/addr4", rig());
        let all = fs::read_to_string(&f).unwrap_or_default();
        let (gone, left): (Vec<&str>, Vec<&str>) = all.lines().partition(|l| l.split(' ').next() == Some(name));
        if gone.is_empty() { return Ok(0); }
        refused("refuse-addr")?;
        for l in &gone { log(&format!("ip addr del {l}")); }
        fs::write(f, left.iter().map(|l| format!("{l}\n")).collect::<String>())?;
        Ok(gone.len())
    }
    pub fn default_to_main(table: u32) -> io::Result<bool> {
        let f = format!("{}/routes4", rig());
        let all = fs::read_to_string(&f).unwrap_or_default();
        let Some(r) = all.lines().find_map(|l| l.strip_prefix(&format!("{table} default "))) else { return Ok(false) };
        if all.lines().any(|l| l.starts_with("main default ")) { return Ok(false); }
        refused("refuse-routes")?;
        log(&format!("ip route add default {r}"));
        fs::write(&f, format!("{all}main default {r}\n"))?;
        Ok(true)
    }
    pub fn zero_entry(path: &str, key: u32) -> io::Result<()> {
        fs::metadata(sysp(path))?;
        refused("refuse-bpf")?;
        log(&format!("bpf {path} {key} 0"));
        fs::write(sysp(path), format!("{key} 0\n"))
    }
}

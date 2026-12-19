//! Android's system properties, bionic's own calls: read one, list them,
//! and set one, which for ctl.start and ctl.stop is asking init.
use std::ffi::{CStr, CString};
use std::os::raw::{c_char, c_int, c_void};

extern "C" {
    fn __system_property_set(name: *const c_char, value: *const c_char) -> c_int;
    fn __system_property_find(name: *const c_char) -> *const c_void;
    fn __system_property_foreach(f: extern "C" fn(*const c_void, *mut c_void), cookie: *mut c_void) -> c_int;
    fn __system_property_read_callback(pi: *const c_void, f: extern "C" fn(*mut c_void, *const c_char, *const c_char, u32), cookie: *mut c_void);
}

extern "C" fn take(cookie: *mut c_void, name: *const c_char, value: *const c_char, _serial: u32) {
    let out = unsafe { &mut *(cookie as *mut Vec<(String, String)>) };
    let s = |p: *const c_char| unsafe { CStr::from_ptr(p) }.to_string_lossy().into_owned();
    out.push((s(name), s(value)));
}
extern "C" fn each(pi: *const c_void, cookie: *mut c_void) {
    unsafe { __system_property_read_callback(pi, take, cookie) };
}

/// One property's value, None when it is not set.
pub fn prop(name: &str) -> Option<String> {
    let n = CString::new(name).ok()?;
    let pi = unsafe { __system_property_find(n.as_ptr()) };
    if pi.is_null() { return None; }
    let mut v: Vec<(String, String)> = vec![];
    unsafe { __system_property_read_callback(pi, take, &mut v as *mut _ as *mut c_void) };
    v.pop().map(|(_, x)| x)
}
/// Every property, name and value.
pub fn props() -> Vec<(String, String)> {
    let mut v: Vec<(String, String)> = vec![];
    unsafe { __system_property_foreach(each, &mut v as *mut _ as *mut c_void) };
    v
}
/// Set a property; false when the property service refused it.
pub fn set_prop(name: &str, value: &str) -> bool {
    let (Ok(n), Ok(v)) = (CString::new(name), CString::new(value)) else { return false };
    unsafe { __system_property_set(n.as_ptr(), v.as_ptr()) == 0 }
}

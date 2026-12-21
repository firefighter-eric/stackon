//! Narrow Apple ABI. The hand schema and replay implementation belong to holdem.
use stackon_holdem::{Game, Hand};
use std::ffi::{CStr, CString, c_char};

fn run(json: &[u8], seat: i32) -> Result<String, &'static str> {
    let hand: Hand = serde_json::from_slice(json).map_err(|_| "牌局记录格式错误")?;
    let game = Game::replay(&hand)?;
    if seat < 0 {
        serde_json::to_string(&game.view)
    } else {
        serde_json::to_string(&game.peek(seat as usize)?)
    }
    .map_err(|_| "无法读取牌局")
}

/// # Safety
/// The caller provides a valid, NUL-terminated UTF-8 buffer for the duration
/// of the call and must release the returned string once with stackon_free.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn stackon_replay(hand: *const c_char, seat: i32) -> *mut c_char {
    let bytes = unsafe { CStr::from_ptr(hand) }.to_bytes();
    let result = run(bytes, seat).unwrap_or_else(|e| serde_json::to_string(e).unwrap());
    // JSON escapes all literal NULs.
    CString::new(result).unwrap().into_raw()
}

/// # Safety
/// Only accepts a live pointer returned by stackon_replay. Never reuse it.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn stackon_free(output: *mut c_char) {
    drop(unsafe { CString::from_raw(output) });
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn round_trip() {
        let data = cr#"{"stacks":[1000,1000],"button":0,"small":5,"big":10,"actions":[]}"#;
        let output = unsafe { stackon_replay(data.as_ptr(), -1) };
        let value: serde_json::Value =
            serde_json::from_slice(unsafe { CStr::from_ptr(output) }.to_bytes()).unwrap();
        unsafe { stackon_free(output) };
        assert_eq!(value["turn"]["call"], 5);
        assert_eq!(value["players"][1]["stack"], 990);
    }
}

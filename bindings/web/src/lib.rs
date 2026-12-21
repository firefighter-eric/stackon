//! Synchronous wasm32 bridge. JS writes the request into an allocated slice,
//! invokes once and copies the result before starting another request.
use stackon_holdem::{Game, Hand};
use std::cell::RefCell;
thread_local! {
    static BUFFER: RefCell<Vec<u8>> = const { RefCell::new(Vec::new()) };
}

#[unsafe(no_mangle)]
pub extern "C" fn reserve(len: usize) -> *mut u8 {
    BUFFER.with_borrow_mut(|buf| {
        buf.resize(len, 0);
        buf.as_mut_ptr()
    })
}

fn respond(data: &[u8], seat: i32) -> Result<Vec<u8>, &'static str> {
    let hand: Hand = serde_json::from_slice(data).map_err(|_| "牌局记录格式错误")?;
    let game = Game::replay(&hand)?;
    if seat >= 0 {
        serde_json::to_vec(&game.peek(seat as usize)?)
    } else {
        serde_json::to_vec(&game.view)
    }
    .map_err(|_| "无法读取牌局")
}

#[unsafe(no_mangle)]
pub extern "C" fn replay(seat: i32) -> usize {
    BUFFER.with_borrow_mut(|buf| {
        *buf = respond(buf, seat).unwrap_or_else(|err| serde_json::to_vec(err).unwrap());
        buf.len()
    })
}

#[unsafe(no_mangle)]
pub extern "C" fn output() -> *const u8 {
    BUFFER.with_borrow(|buf| buf.as_ptr())
}

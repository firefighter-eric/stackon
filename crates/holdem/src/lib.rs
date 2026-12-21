//! Deterministic single-hand state machine. A missing deck means a physical
//! deal. Nothing here reads a clock, uses randomness or accesses UI state.
use serde::{Deserialize, Serialize};
use stackon_cards::{Card, best};
use stackon_ledger::{Chips, Result, Seat, Split, payout, split};

#[derive(Debug, Clone, Deserialize)]
pub struct Hand {
    pub stacks: Vec<Chips>,
    pub button: Seat,
    pub small: Chips,
    pub big: Chips,
    pub deck: Option<Vec<Card>>,
    pub actions: Vec<Action>,
}

#[derive(Debug, Clone, Deserialize, Serialize)]
#[serde(tag = "type", rename_all = "camelCase")]
pub enum Action {
    Fold { seat: Seat },
    Call { seat: Seat },
    Raise { seat: Seat, to: Chips },
    Deal,
    Show,
    Pay { picks: Vec<Vec<Seat>> },
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize)]
#[serde(rename_all = "camelCase")]
pub enum Phase {
    Betting,
    Deal,
    Reveal,
    Settle,
    Complete,
}

#[derive(Debug, Serialize)]
pub struct Player {
    pub stack: Chips,
    pub live: bool,
    pub paid: Chips,
    pub round: Chips,
    /// Level at the conclusion of this player's last action (posting blinds is not action).
    pub acted: Option<Chips>,
}
impl Player {
    fn able(&self) -> bool {
        self.stack > 0 && self.live
    }
    fn put(&mut self, amount: Chips) {
        self.stack -= amount;
        self.paid += amount;
        self.round += amount;
    }
}

#[derive(Debug, Serialize)]
pub struct Choices {
    pub seat: Seat,
    pub call: Chips,
    pub min: Chips,
    pub max: Chips,
    pub block: Option<&'static str>,
}

#[derive(Debug, Serialize)]
pub struct View {
    pub players: Vec<Player>,
    pub sb: Seat,
    pub bb: Seat,
    pub phase: Phase,
    pub street: u8,
    pub high: Chips,
    pub step: Chips,
    pub turn: Option<Choices>,
    pub board: Vec<Card>,
    pub pots: Option<Split>,
    pub winners: Vec<Vec<Seat>>,
    pub shown: Vec<Option<[Card; 2]>>,
    pub ranks: Vec<Option<u8>>,
    pub awards: Vec<Chips>,
    pub runout: bool,
}

struct Cards {
    holes: Vec<Option<[Card; 2]>>,
    community: [Card; 5],
}
impl Cards {
    fn deal(hand: &Hand, sb: Seat) -> Result<Option<Self>> {
        let Some(deck) = &hand.deck else {
            return Ok(None);
        };
        let mut check = deck.clone();
        check.sort_unstable();
        if !check.into_iter().eq(0..52) {
            return Err("牌堆有误");
        }
        let n = hand.stacks.len();
        let mut holes = vec![None; n];
        let count = hand.stacks.iter().filter(|v| **v > 0).count();
        let mut k = 0;
        for j in 0..n {
            let seat = (sb + j) % n;
            if hand.stacks[seat] > 0 {
                holes[seat] = Some([deck[k], deck[count + k]]);
                k += 1;
            }
        }
        let i = 2 * count;
        Ok(Some(Self {
            holes,
            community: [
                deck[i + 1],
                deck[i + 2],
                deck[i + 3],
                deck[i + 5],
                deck[i + 7],
            ],
        }))
    }
}

pub struct Game {
    button: Seat,
    big: Chips,
    initial: Chips,
    cards: Option<Cards>,
    pub view: View,
}

impl Game {
    pub fn replay(hand: &Hand) -> Result<Self> {
        let n = hand.stacks.len();
        if !(2..=9).contains(&n)
            || hand.button >= n
            || hand.stacks[hand.button] == 0
            || hand.stacks.iter().any(|&v| v > 1_000_000_000_000)
        {
            return Err("庄位、筹码或人数无效");
        }
        let active = hand.stacks.iter().filter(|v| **v > 0).count();
        if active < 2 || hand.small == 0 || hand.small >= hand.big || hand.big > 1_000_000_000 {
            return Err("至少两人入座，大盲需高于小盲");
        }
        let next = |from: Seat| {
            (1..n)
                .map(|i| (from + i) % n)
                .find(|&i| hand.stacks[i] > 0)
                .unwrap()
        };
        let sb = if active == 2 {
            hand.button
        } else {
            next(hand.button)
        };
        let bb = next(sb);
        let mut players: Vec<_> = hand
            .stacks
            .iter()
            .map(|&stack| Player {
                stack,
                live: stack > 0,
                paid: 0,
                round: 0,
                acted: None,
            })
            .collect();
        for (i, blind) in [(sb, hand.small), (bb, hand.big)] {
            let p = &mut players[i];
            p.put(p.stack.min(blind));
        }
        let mut game = Self {
            button: hand.button,
            big: hand.big,
            initial: hand.stacks.iter().sum(),
            cards: Cards::deal(hand, sb)?,
            view: View {
                players,
                sb,
                bb,
                phase: Phase::Betting,
                street: 0,
                high: hand.big,
                step: hand.big,
                turn: None,
                board: vec![],
                pots: None,
                winners: vec![],
                shown: vec![None; n],
                ranks: vec![None; n],
                awards: vec![0; n],
                runout: false,
            },
        };
        game.advance(bb)?;
        for action in &hand.actions {
            game.apply(action)?;
        }
        Ok(game)
    }

    /// Fetch only the requested private pair, and never resurrect a folded hand.
    pub fn peek(&self, i: Seat) -> Result<[Card; 2]> {
        if !matches!(self.view.phase, Phase::Betting | Phase::Reveal)
            || !self.view.players.get(i).is_some_and(|p| p.live)
        {
            return Err("现在不能看牌");
        }
        self.cards
            .as_ref()
            .and_then(|c| c.holes[i])
            .ok_or("实体牌模式")
    }

    pub fn apply(&mut self, action: &Action) -> Result<()> {
        let v = &mut self.view;
        match (v.phase, action) {
            (
                Phase::Betting,
                Action::Fold { seat } | Action::Call { seat } | Action::Raise { seat, .. },
            ) => {
                let t = v.turn.as_ref().ok_or("本轮已结束")?;
                if *seat != t.seat {
                    return Err("还没轮到这个座位");
                }
                let p = &mut v.players[*seat];
                match *action {
                    Action::Fold { .. } => {
                        if t.call == 0 {
                            return Err("可直接过牌");
                        }
                        p.live = false;
                    }
                    Action::Call { .. } => p.put(t.call),
                    Action::Raise { to, .. } => {
                        if let Some(reason) = t.block {
                            return Err(reason);
                        }
                        if to <= v.high || to > t.max || (to < t.min && to != t.max) {
                            return Err("加注金额不合法");
                        }
                        let increase = to - v.high;
                        if increase >= v.step {
                            v.step = increase;
                        }
                        p.put(to - p.round);
                        v.high = to;
                    }
                    _ => unreachable!(),
                }
                p.acted = Some(p.round);
                self.advance(*seat)?;
            }
            (Phase::Deal, Action::Deal) => self.next_street()?,
            (Phase::Reveal, Action::Show) => self.settle(true)?,
            (Phase::Settle, Action::Pay { picks }) => {
                if !v.winners.is_empty() && picks != &v.winners {
                    return Err("牌面已确定赢家");
                }
                let pots = v.pots.as_ref().ok_or("尚无底池")?;
                let awards = payout(pots, picks, self.button)?;
                for (i, p) in v.players.iter_mut().enumerate() {
                    p.stack += awards[i] + pots.refunds[i];
                }
                v.winners = picks.clone();
                v.awards = awards;
                v.phase = Phase::Complete;
            }
            _ => return Err("该操作不属于当前阶段"),
        }
        let v = &self.view;
        if v.players
            .iter()
            .map(|p| {
                p.stack
                    + if v.phase == Phase::Complete {
                        0
                    } else {
                        p.paid
                    }
            })
            .sum::<Chips>()
            != self.initial
        {
            return Err("筹码总额异常");
        }
        Ok(())
    }

    fn advance(&mut self, after: Seat) -> Result<()> {
        let v = &mut self.view;
        v.turn = None;
        if v.players.iter().filter(|p| p.live).count() == 1 {
            return self.settle(false);
        }
        let able = v.players.iter().filter(|p| p.able()).count();
        if able < 2 {
            // There is no side action. A short BB can only be called for actual chips.
            v.high = v.players.iter().map(|p| p.round).max().unwrap();
        }
        let n = v.players.len();
        for j in 1..=n {
            let i = (after + j) % n;
            let p = &v.players[i];
            if !p.able() || (p.round == v.high && (p.acted.is_some() || able < 2)) {
                continue;
            }
            let max = p.round + p.stack;
            let block = if max <= v.high {
                Some("筹码只够跟注")
            } else if able < 2 {
                Some("其他玩家均已全下")
            } else if p.acted.is_some_and(|old| v.high - old < v.step) {
                Some("短码全下未达到完整加注额")
            } else {
                None
            };
            v.turn = Some(Choices {
                seat: i,
                call: (v.high - p.round).min(p.stack),
                min: v.high + v.step,
                max,
                block,
            });
            return Ok(());
        }
        v.runout = able < 2;
        if v.street == 3 {
            return self.showdown();
        }
        if self.cards.is_none() {
            v.phase = Phase::Deal;
            Ok(())
        } else {
            self.next_street()
        }
    }

    fn next_street(&mut self) -> Result<()> {
        let v = &mut self.view;
        v.street = if v.runout { 3 } else { v.street + 1 };
        v.high = 0;
        v.step = self.big;
        for p in &mut v.players {
            p.acted = None;
            p.round = 0;
        }
        if let Some(cards) = &self.cards {
            v.board = cards.community[..2 + v.street as usize].to_vec();
        }
        if v.runout {
            return self.showdown();
        }
        v.phase = Phase::Betting;
        self.advance(self.button)
    }

    fn showdown(&mut self) -> Result<()> {
        if self.cards.is_some() {
            self.view.phase = Phase::Reveal;
            Ok(())
        } else {
            self.settle(false)
        }
    }

    fn settle(&mut self, show: bool) -> Result<()> {
        let v = &mut self.view;
        let paid: Vec<_> = v.players.iter().map(|p| p.paid).collect();
        let live: Vec<_> = v.players.iter().map(|p| p.live).collect();
        let pots = split(&paid, &live)?;
        if show {
            let cards = self.cards.as_ref().ok_or("没有电子牌")?;
            let mut scores = vec![[0; 6]; live.len()];
            for (i, &in_hand) in live.iter().enumerate() {
                if in_hand {
                    let pair = cards.holes[i].ok_or("缺少底牌")?;
                    let score = best(pair, cards.community);
                    v.shown[i] = Some(pair);
                    v.ranks[i] = Some(score[0]);
                    scores[i] = score;
                }
            }
            for pot in &pots.pots {
                let high = pot
                    .eligible
                    .iter()
                    .map(|&i| scores[i])
                    .max()
                    .ok_or("缺少赢家")?;
                v.winners.push(
                    pot.eligible
                        .iter()
                        .copied()
                        .filter(|&i| scores[i] == high)
                        .collect(),
                );
            }
        } else if pots.pots.iter().all(|p| p.eligible.len() == 1) {
            v.winners = pots.pots.iter().map(|p| p.eligible.clone()).collect();
        }
        v.pots = Some(pots);
        v.phase = Phase::Settle;
        Ok(())
    }
}

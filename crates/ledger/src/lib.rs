//! Table stakes in indivisible units. No card or turn state enters this layer.
use serde::Serialize;
pub type Chips = u64;
pub type Seat = usize;
pub type Result<T> = std::result::Result<T, &'static str>;

#[derive(Clone, Debug, Serialize, PartialEq, Eq)]
pub struct Pot {
    pub amount: Chips,
    pub eligible: Vec<Seat>,
}

#[derive(Debug, Serialize)]
pub struct Split {
    pub pots: Vec<Pot>,
    pub refunds: Vec<Chips>,
}

pub fn split(paid: &[Chips], live: &[bool]) -> Result<Split> {
    if paid.len() != live.len() || !live.contains(&true) {
        return Err("座位或获奖资格异常");
    }
    let mut levels = paid.to_vec();
    levels.sort_unstable();
    levels.dedup();
    let mut result = Split {
        pots: vec![],
        refunds: vec![0; paid.len()],
    };
    let mut last = 0;
    for level in levels.into_iter().filter(|&v| v > 0) {
        let contributors: Vec<_> = (0..paid.len()).filter(|&i| paid[i] >= level).collect();
        let amount = (level - last)
            .checked_mul(contributors.len() as Chips)
            .ok_or("筹码过多")?;
        last = level;
        if contributors.len() == 1 {
            result.refunds[contributors[0]] = amount;
            continue;
        }
        let eligible: Vec<_> = contributors.into_iter().filter(|&i| live[i]).collect();
        if eligible.is_empty() {
            return Err("底池无人可赢");
        }
        if let Some(prev) = result.pots.last_mut().filter(|p| p.eligible == eligible) {
            prev.amount = prev.amount.checked_add(amount).ok_or("筹码过多")?;
        } else {
            result.pots.push(Pot { amount, eligible });
        }
    }
    Ok(result)
}

/// Odd chips go clockwise starting with the first winner left of the button.
pub fn payout(split: &Split, winners: &[Vec<Seat>], button: Seat) -> Result<Vec<Chips>> {
    let seats = split.refunds.len();
    if button >= seats || winners.len() != split.pots.len() {
        return Err("请为每个底池选择赢家");
    }
    let mut awards = vec![0u64; seats];
    for (pot, picks) in split.pots.iter().zip(winners) {
        if picks.is_empty()
            || picks
                .iter()
                .any(|i| !pot.eligible.contains(i) || *i >= seats)
        {
            return Err("请选择有资格的赢家");
        }
        let mut order = picks.clone();
        order.sort_unstable_by_key(|&i| (i + seats - button - 1) % seats);
        order.dedup();
        if order.len() != picks.len() {
            return Err("赢家不能重复");
        }
        let count = order.len() as Chips;
        for (pos, i) in order.into_iter().enumerate() {
            let share = pot.amount / count + Chips::from((pos as Chips) < pot.amount % count);
            awards[i] = awards[i].checked_add(share).ok_or("筹码过多")?;
        }
    }
    Ok(awards)
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn layers() {
        let cases = [
            (
                vec![5, 10],
                vec![false, true],
                vec![vec![1]],
                vec![0, 5],
                vec![0, 10],
            ),
            (
                vec![100, 250, 400],
                vec![true; 3],
                vec![vec![0], vec![1]],
                vec![0, 0, 150],
                vec![300, 300, 0],
            ),
            (
                vec![25, 50, 50],
                vec![false, true, true],
                vec![vec![2, 1]],
                vec![0; 3],
                vec![0, 63, 62],
            ),
            (
                vec![50, 100, 200, 200],
                vec![true; 4],
                vec![vec![0], vec![1], vec![3, 2]],
                vec![0; 4],
                vec![200, 150, 100, 100],
            ),
        ];
        for (paid, live, picks, refund, award) in cases {
            let s = split(&paid, &live).unwrap();
            assert_eq!(s.refunds, refund);
            assert_eq!(payout(&s, &picks, 0), Ok(award));
        }
    }
    #[test]
    fn invalid_award() {
        let s = split(&[10, 10, 10], &[false, true, true]).unwrap();
        for picks in [vec![], vec![vec![0]], vec![vec![1, 1]], vec![vec![]]] {
            assert!(payout(&s, &picks, 0).is_err());
        }
    }
}

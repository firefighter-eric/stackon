//! Cards 0..52, grouped by suit, ranks 2 through ace. No suit breaks a tie.
pub type Card = u8;
pub type Rank = [u8; 6];

fn score(cards: [Card; 5]) -> Rank {
    let mut counts = [0u8; 15];
    for c in cards {
        counts[(c % 13 + 2) as usize] += 1;
    }
    let flush = cards.iter().all(|c| c / 13 == cards[0] / 13);
    let mut groups = [(0u8, 0u8); 5];
    let mut len = 0;
    for (i, &count) in counts.iter().enumerate() {
        if count > 0 {
            groups[len] = (count, i as u8);
            len += 1;
        }
    }
    groups.sort_unstable_by(|a, b| b.cmp(a));
    let [a, b, c, d, e] = groups.map(|g| g.1);
    let straight = if len == 5 && a - e == 4 {
        a
    } else if [a, b, c, d, e] == [14, 5, 4, 3, 2] {
        5
    } else {
        0
    };
    match (groups[0].0, groups[1].0, flush, straight) {
        (_, _, true, s) if s > 0 => [8, s, 0, 0, 0, 0],
        (4, ..) => [7, a, b, 0, 0, 0],
        (3, 2, ..) => [6, a, b, 0, 0, 0],
        (_, _, true, _) => [5, a, b, c, d, e],
        (_, _, _, s) if s > 0 => [4, s, 0, 0, 0, 0],
        (3, ..) => [3, a, b, c, 0, 0],
        (2, 2, ..) => [2, a, b, c, 0, 0],
        (2, ..) => [1, a, b, c, d, 0],
        _ => [0, a, b, c, d, e],
    }
}

pub fn best(hole: [Card; 2], board: [Card; 5]) -> Rank {
    let cards = [
        hole[0], hole[1], board[0], board[1], board[2], board[3], board[4],
    ];
    let mut best = [0; 6];
    for i in 0..3 {
        for j in i + 1..4 {
            for k in j + 1..5 {
                for l in k + 1..6 {
                    for m in l + 1..7 {
                        best = best.max(score([cards[i], cards[j], cards[k], cards[l], cards[m]]));
                    }
                }
            }
        }
    }
    best
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn hand_order() {
        assert_eq!(best([12, 0], [1, 2, 3, 20, 45]), [8, 5, 0, 0, 0, 0]);
        assert_eq!(best([12, 25], [38, 0, 13, 26, 50]), [6, 14, 2, 0, 0, 0]);
        assert_eq!(best([12, 25], [38, 51, 13, 26, 50]), [7, 14, 13, 0, 0, 0]);
        assert_eq!(
            best([0, 45], [8, 9, 10, 11, 12]),
            best([13, 17], [8, 9, 10, 11, 12])
        );
    }
    #[test]
    fn all_five_card_hands() {
        let mut counts = [0; 9];
        for a in 0..48 {
            for b in a + 1..49 {
                for c in b + 1..50 {
                    for d in c + 1..51 {
                        for e in d + 1..52 {
                            counts[score([a, b, c, d, e])[0] as usize] += 1;
                        }
                    }
                }
            }
        }
        assert_eq!(
            counts,
            [1302540, 1098240, 123552, 54912, 10200, 5108, 3744, 624, 40]
        );
    }
}

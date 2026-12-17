class_name FightKinds
## Die Beschreibungen der Kampfformen (ADR 0040, Punkt 4), wie sie die Lauf- und
## Wellensignale tragen: `kind` zum Gruppieren und Protokollieren, `answer_mode` als Merkmal,
## nach dem Regeln fragen.

## `answer_mode`: getippt unter Zeitdruck, aus Karten gewählt.
const TYPED := "typed"
const CHOICE := "choice"

const WAVES := {"kind": "waves", "answer_mode": TYPED}
const RAMPART := {"kind": "rampart", "answer_mode": CHOICE}

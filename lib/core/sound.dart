/// The four sounds of a piece on the board. Tests and phones: silent.
enum Knock { move, take, check, end }

void wakeSound() {}
void knock(Knock k, {double after = 0}) {}

// Spins 0 and 1 represent two enemies; positive alignment favors equal spins.
// Godot supplies normalized offsets and chooses what returned spins mean.
process ising_pair(offset_a: real, offset_b: real, alignment: real) {
  return ising(
    field(0, -clamp(offset_a, -1, 1)),
    field(1, -clamp(offset_b, -1, 1)),
    coupling(0, 1, -clamp(alignment, -1, 1))
  );
}

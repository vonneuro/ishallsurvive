// Decode one measurement, not an average or a movement rule.
process decode_pbit(samples: vector) {
  return sign(last(samples));
}

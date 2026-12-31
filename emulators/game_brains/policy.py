"""The behaviour policy the game's hardware brains learn (SimpleGame/scripts/behaviour_brain.gd).

An enemy senses four yes/no conditions and picks one of four behaviours. The state index puts sense 0 in the most
significant bit, the order the Akida input codes use (x0 = MSB).

    senses      NEAR   the player is within half the detection range
                ABOVE  the player stands on something higher (more than 48 px up)
                HURT   the enemy has lost health
                TIRED  the enemy has pressed the player for a while (4 s) and needs a rest
    behaviours  RETREAT  back away from the player
                HOLD     stand still
                FLANK    run past the player to the far side
                CHASE    run at the player

Behaviours are in priority order: a brain whose neuron for RETREAT fires retreats, whatever else fires.
"""
SENSES = ["NEAR", "ABOVE", "HURT", "TIRED"]
BEHAVIOURS = ["RETREAT", "HOLD", "FLANK", "CHASE"]
STATES = 16


def bits(state: int) -> list[int]:
    """Sense values of a state, sense 0 first (the most significant bit)."""
    return [(state >> (3 - i)) & 1 for i in range(4)]


def behaviour(state: int) -> int:
    near, above, hurt, tired = bits(state)
    if near and hurt:
        return 0                                   # RETREAT: hurt and close
    if above or (tired and not near):
        return 1                                   # HOLD: wait below, or rest while far
    if near and not tired:
        return 2                                   # FLANK: fresh and close
    return 3                                       # CHASE


TABLE = [behaviour(s) for s in range(STATES)]


def table_rows() -> list[dict]:
    return [{"state": s, "senses": dict(zip(SENSES, bits(s))), "behaviour": BEHAVIOURS[TABLE[s]]} for s in range(STATES)]

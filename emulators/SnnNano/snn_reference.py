"""Reference model of SnnNano.ino, the leaky integrate-and-fire network on the Nano.

Three things in one file, so the driver, the tests and the user scripts all agree with the firmware:

* ``Engine``  the firmware's algorithm, step for step, in float32 (what the Nano computes, up to the last bit of
              its soft-float library) or in float64 (the model itself, the "software reference").
* ``SimRig``  the firmware's serial protocol on top of an Engine, so the driver can run with no Nano.
* ``build_network`` / ``execute`` / ``assemble``  turn the parameters of the ``simulate`` operation into the
              command lines, run them on a rig (a real Nano or a SimRig) and shape the result.

Model, for neuron i (u = V - V_rest, mV; time in ms):

    tau_m du/dt = -u + s + e        e = drive * w_lsb
    tau_s ds/dt = -s                s += W[i][j] * w_lsb when a spike of neuron j arrives, delay_j later
    u >= theta  ->  spike, u = u_reset, clamped for t_ref          (theta = V_th - V_rest)

Each step dt integrates the linear part exactly (exponential Euler), so dt sets the spike-time resolution only.
A spike is stamped with the number of steps done when it was detected: t = steps * dt. A delay of d ms lands the
input at the start of the step d/dt + 1 steps later, i.e. d ms after the stamp.
"""
from __future__ import annotations

import math
import threading

import numpy as np

NMAX = 16
RING = 128
MAX_RECORDED = 4
MAXTERMS = 64
MAX_SAMPLES = 2000

# The neuron and run parameters of the `simulate` operation, with the defaults the firmware starts from.
DEFAULTS = dict(n=4, duration_ms=100.0, dt_ms=0.1, tau_m_ms=20.0, tau_s_ms=5.0, v_rest_mv=-70.0, v_reset_mv=-70.0,
                v_th_mv=-50.0, t_ref_ms=2.0, w_lsb_mv=0.25, synapses=[], delay_ms=[], drive_mv=[],
                poisson_rate_hz=[], poisson_weight=[], stimuli=[], record_v=[], record_every_ms=1.0, seed=1)


def _round_half_away(x: float) -> int:
    return int(math.floor(abs(x) + 0.5)) * (1 if x >= 0 else -1)


def _parity16(x: int) -> int:
    return bin(x & 0xFFFF).count("1") & 1


def fexp_neg(x, F=np.float32):
    """exp(x) for x <= 0 as the firmware computes it: 2^(x log2 e) with a degree-7 polynomial on the fraction. Only
    +, * and exact scalings, in the firmware's order, so float32 results agree with the chip to the last bit."""
    y = F(x) * F(1.44269504)
    if y < F(-16.0):
        return F(0.0)
    fl = np.floor(y)
    f = y - fl
    p = F(1.0) + f * (F(0.6931472) + f * (F(0.2402265) + f * (F(0.05550411) + f * (F(0.009618129)
        + f * (F(0.001333356) + f * (F(0.0001540353) + f * F(0.0000152527)))))))
    return F(np.ldexp(p, int(fl)))


class NetworkError(ValueError):
    """The parameters do not describe a network the hardware can run."""


# ------------------------------------------------------------------------------------------ the network
def build_network(p: dict) -> dict:
    """Check the parameters, quantise them as the Nano stores them (8-bit weights, delays in steps) and return
    the network the command lines are made from. Raises NetworkError with a message for the user."""
    q = {**DEFAULTS, **{k: v for k, v in p.items() if v is not None}}
    n, dt, w_lsb = int(q["n"]), float(q["dt_ms"]), float(q["w_lsb_mv"])
    if not 1 <= n <= NMAX:
        raise NetworkError(f"n must be 1..{NMAX}")
    if not 0.005 <= dt <= 5:
        raise NetworkError("dt_ms must be between 0.005 and 5")
    tau_m, tau_s = float(q["tau_m_ms"]), float(q["tau_s_ms"])
    v_rest, v_reset, v_th, t_ref = (float(q[k]) for k in ("v_rest_mv", "v_reset_mv", "v_th_mv", "t_ref_ms"))
    if not (0.1 <= tau_m <= 1000 and 0.1 <= tau_s <= 1000):
        raise NetworkError("tau_m_ms and tau_s_ms must be between 0.1 and 1000")
    if not v_th > v_rest:
        raise NetworkError("v_th_mv must be above v_rest_mv")
    if not v_th > v_reset:
        raise NetworkError("v_th_mv must be above v_reset_mv")
    ref_steps = _round_half_away(t_ref / dt)
    if t_ref < 0 or ref_steps > 255:
        raise NetworkError(f"t_ref_ms must be between 0 and {255 * dt:g} ms at dt = {dt:g} ms")
    steps = _round_half_away(float(q["duration_ms"]) / dt)
    if steps < 1:
        raise NetworkError("duration_ms is shorter than one step")

    def per_neuron(name: str, values, fill=0):
        values = list(values or [])
        if len(values) > n:
            raise NetworkError(f"{name} has {len(values)} entries for {n} neurons")
        return values + [fill] * (n - len(values))

    weights = [[0] * n for _ in range(n)]                    # weights[post][pre]
    notes = []
    for k, syn in enumerate(q["synapses"]):
        pre, post, w = syn
        if int(pre) != pre or int(post) != post or int(w) != w:
            raise NetworkError(f"synapses[{k}] = {syn}: pre, post and weight must be integers")
        pre, post, w = int(pre), int(post), int(w)
        if not (0 <= pre < n and 0 <= post < n):
            raise NetworkError(f"synapses[{k}] = {syn}: neurons are 0..{n - 1}")
        if not -128 <= w <= 127:
            raise NetworkError(f"synapses[{k}] = {syn}: the weight is a signed 8-bit number, -128..127")
        if weights[post][pre] != 0:
            notes.append(f"synapse {pre}->{post} given twice: the later weight is used")
        weights[post][pre] = w

    drive = []
    for i, mv in enumerate(per_neuron("drive_mv", q["drive_mv"], 0.0)):
        units = _round_half_away(float(mv) / w_lsb)
        if not -128 <= units <= 127:
            raise NetworkError(f"drive_mv[{i}] = {mv} mV is outside +-{127 * w_lsb:g} mV (8 bits of {w_lsb:g} mV)")
        drive.append(units)

    delay_steps = []
    for i, ms in enumerate(per_neuron("delay_ms", q["delay_ms"], 0.0)):
        d = _round_half_away(float(ms) / dt) + 1
        if float(ms) < 0 or d > RING - 1:
            raise NetworkError(f"delay_ms[{i}] = {ms} ms: delays go from 0 to {(RING - 2) * dt:g} ms at dt = {dt:g} ms")
        delay_steps.append(d)

    rate = [float(x) for x in per_neuron("poisson_rate_hz", q["poisson_rate_hz"], 0.0)]
    for i, hz in enumerate(rate):
        if hz < 0 or hz * dt / 1000.0 > 0.5:
            raise NetworkError(f"poisson_rate_hz[{i}] = {hz}: at most one input spike per step, "
                               f"so at most {500.0 / dt:g} Hz at dt = {dt:g} ms")
    pw = per_neuron("poisson_weight", q["poisson_weight"], 0)
    pw = [int(x) for x in pw]
    if any(not -128 <= x <= 127 for x in pw):
        raise NetworkError("poisson_weight is a signed 8-bit number, -128..127")

    events = []
    for k, ev in enumerate(q["stimuli"]):
        t_ms, neuron, w = ev
        step = _round_half_away(float(t_ms) / dt)
        if not 0 <= step < steps:
            raise NetworkError(f"stimuli[{k}] = {ev}: the time must be inside the run, 0..{steps * dt:g} ms")
        if int(neuron) != neuron or not 0 <= neuron < n:
            raise NetworkError(f"stimuli[{k}] = {ev}: the neuron must be 0..{n - 1}")
        if int(w) != w or not -128 <= w <= 127:
            raise NetworkError(f"stimuli[{k}] = {ev}: the weight is a signed 8-bit number, -128..127")
        events.append((step, int(neuron), int(w)))
    events.sort(key=lambda e: e[0])

    record = sorted(set(int(i) for i in q["record_v"]))
    if len(record) > MAX_RECORDED or any(not 0 <= i < n for i in record):
        raise NetworkError(f"record_v takes up to {MAX_RECORDED} neurons, each 0..{n - 1}")
    rec_every = max(1, _round_half_away(float(q["record_every_ms"]) / dt))

    return dict(n=n, dt=dt, tau_m=tau_m, tau_s=tau_s, v_rest=v_rest, v_reset=v_reset, v_th=v_th, t_ref=t_ref,
                w_lsb=w_lsb, weights=weights, drive=drive, delay_steps=delay_steps, rate_hz=rate, pw=pw,
                steps=steps, events=events, record=record, rec_every=rec_every, seed=int(q["seed"]), notes=notes)


# ---------------------------------------------------------------------------------------------- engine
class Engine:
    """SnnNano.ino in Python. dtype np.float32 mirrors the chip; np.float64 is the model without rounding."""

    def __init__(self, dtype=np.float32):
        self.F = dtype
        F = dtype
        self.n, self.dt, self.tau_m, self.tau_s = 4, F(0.1), F(20.0), F(5.0)
        self.v_rest, self.v_reset, self.v_th, self.t_ref, self.w_lsb = F(-70.0), F(-70.0), F(-50.0), F(2.0), F(0.25)
        self.rng = 2463534242
        self.e = np.zeros(NMAX, dtype=F)
        self.y = np.zeros(NMAX, dtype=F)
        self.mode, self.pn, self.pnt, self.pstate = 0, 12, 0, 0               # the p-spin model's state (mode 1)
        self.pterms_store = {}                                               # term slots set by tset, used up to tcount
        self.clear()

    # --- the p-spin model: E(s) = - sum_t J_t prod_{i in t} s_i, s_i = +1 when bit i of the state is set
    def p_terms(self) -> list:
        """The terms in use: the stored slots up to tcount (an unset slot is the empty term)."""
        return [self.pterms_store.get(k, (0, 0)) for k in range(self.pnt)]

    def p_field(self, i: int, terms: list) -> int:
        bit, neg, h = 1 << i, ~self.pstate & 0xFFFF, 0
        for mask, j in terms:
            if mask & bit:
                h += -j if _parity16(mask & ~bit & neg) else j
        return h

    def p_energy(self) -> int:
        neg = ~self.pstate & 0xFFFF
        return -sum(-j if _parity16(mask & neg) else j for mask, j in self.p_terms())

    def p_sweeps(self, sweeps, t0, t1, burn, thin, cancelled=None) -> dict:
        """Metropolis sweeps, as the firmware does them. Returns the samples [(sweep, state, E)] and the end state."""
        F = self.F
        t0, t1 = F(t0), F(t1)
        dT = (t1 - t0) / F(sweeps - 1) if sweeps > 1 else F(0.0)
        terms = self.p_terms()
        en = self.p_energy()
        best, best_state, accepted, done, samples = en, self.pstate, 0, 0, []
        for k in range(sweeps):
            if (k & 7) == 0 and cancelled is not None and cancelled():
                break
            inv_t = F(1.0) / (t0 + F(k) * dT)
            for i in range(self.pn):
                h = self.p_field(i, terms)
                d_e = 2 * h if (self.pstate >> i) & 1 else -2 * h
                take = d_e <= 0
                if not take:
                    take = F(self._rnd16()) < fexp_neg(-F(d_e) * inv_t, F) * F(65536.0)
                if take:
                    self.pstate ^= 1 << i
                    en += d_e
                    accepted += 1
                    if en < best:
                        best, best_state = en, self.pstate
            done = k + 1
            if thin and done > burn and (done - burn - 1) % thin == 0:
                samples.append((done, self.pstate, en))
        return dict(samples=samples, done=done, accepted=accepted, best=best, best_state=best_state,
                    state=self.pstate, energy=en, aborted=done < sweeps)

    # --- configuration (the same checks as the firmware)
    def clear(self):
        F = self.F
        self.W = np.zeros((NMAX, NMAX), dtype=np.int32)
        self.drv = np.zeros(NMAX, dtype=np.int32)
        self.pw = np.zeros(NMAX, dtype=np.int32)
        self.dly = np.ones(NMAX, dtype=np.int32)
        self.rate = np.zeros(NMAX, dtype=F)
        self.e = np.zeros(NMAX, dtype=F)
        self.y = np.zeros(NMAX, dtype=F)
        self.rec_mask = self.rec_every = 0
        self.derive()
        self.reset()

    def reset(self):
        F = self.F
        self.s = np.zeros(NMAX, dtype=F)
        self.acc = np.zeros(NMAX, dtype=np.int32)
        self.refc = np.zeros(NMAX, dtype=np.int32)
        self.ring = np.zeros(RING, dtype=np.int64)
        self.rv = np.zeros(NMAX, dtype=F)
        self.y = (-self.e).astype(F)
        self.step_count = 0

    def derive(self):
        F = self.F
        self.theta = F(self.v_th - self.v_rest)
        self.u_reset = F(self.v_reset - self.v_rest)
        self.dm = np.exp(F(-self.dt) / self.tau_m).astype(F)
        self.dsyn = np.exp(F(-self.dt) / self.tau_s).astype(F)
        if abs(self.tau_s - self.tau_m) < F(1e-3) * self.tau_m:
            self.cs = F((self.dt / self.tau_m) * self.dm)
        else:
            self.cs = F(self.tau_s / (self.tau_s - self.tau_m) * (self.dsyn - self.dm))
        self.ref_steps = min(255, _round_half_away(float(self.t_ref / self.dt)))
        en = (self.drv.astype(F) * self.w_lsb).astype(F)
        self.y = (self.y + (self.e - en)).astype(F)
        self.e = en
        self.thY = (self.theta - en).astype(F)
        self.yRst = (self.u_reset - en).astype(F)
        p = (((self.rate * self.dt) * F(0.001)) * F(65536.0)).astype(F)
        self.pthr = np.where(p >= F(65535.0), 65535, p.astype(np.int64)).astype(np.int64)

    def cfg(self, n, dt, tau_m, tau_s, v_rest, v_reset, v_th, t_ref, w_lsb):
        F = self.F
        values = [F(x) for x in (dt, tau_m, tau_s, v_rest, v_reset, v_th, t_ref, w_lsb)]
        dt, tau_m, tau_s, v_rest, v_reset, v_th, t_ref, w_lsb = values
        if not (1 <= n <= NMAX and 0.005 <= dt <= 5 and 0.1 <= tau_m <= 1000 and 0.1 <= tau_s <= 1000
                and v_th > v_reset and 0 <= t_ref <= 255 * dt and w_lsb > 0):
            raise ValueError("RANGE")
        self.n, self.dt, self.tau_m, self.tau_s = int(n), dt, tau_m, tau_s
        self.v_rest, self.v_reset, self.v_th, self.t_ref, self.w_lsb = v_rest, v_reset, v_th, t_ref, w_lsb
        self.derive()

    # --- the integration
    def _rnd16(self) -> int:
        x = self.rng
        x ^= (x << 13) & 0xFFFFFFFF
        x ^= x >> 17
        x ^= (x << 5) & 0xFFFFFFFF
        self.rng = x
        return x >> 16

    def step(self) -> int:
        F, n = self.F, self.n
        idx = (self.step_count + 1 - self.dly[:n]) & (RING - 1)
        fired = ((self.ring[idx] >> np.arange(n)) & 1).astype(bool)
        if fired.any():
            self.acc[:n] += self.W[:n, :n][:, fired].sum(axis=1).astype(np.int32)
        for j in range(n):
            if self.pthr[j] and self._rnd16() < self.pthr[j]:
                self.acc[j] += self.pw[j]
        acc = self.acc[:n]
        sj = self.s[:n].copy()
        nz = acc != 0
        sj[nz] = (sj[nz] + acc[nz].astype(F) * self.w_lsb).astype(F)
        self.acc[:n] = 0
        yj = self.y[:n]
        refm = self.refc[:n] > 0
        integrated = ((yj * self.dm).astype(F) + (self.cs * sj).astype(F)).astype(F)
        ynew = np.where(refm, self.yRst[:n], integrated).astype(F)
        self.rv[:n] = ynew
        spike = (~refm) & (ynew >= self.thY[:n])
        self.refc[:n] = np.where(refm, self.refc[:n] - 1, np.where(spike, self.ref_steps, self.refc[:n]))
        self.y[:n] = np.where(spike, self.yRst[:n], ynew).astype(F)
        self.s[:n] = np.where(sj != 0, (sj * self.dsyn).astype(F), F(0)).astype(F)
        return sum(1 << int(j) for j in np.nonzero(spike)[0])

    def run(self, steps: int, cancelled=None):
        """Returns (events [(step, mask)], samples [(step, [centi-mV])], spike count)."""
        F = self.F
        events, samples, spikes = [], [], 0
        recorded = [j for j in range(self.n) if (self.rec_mask >> j) & 1]
        for k in range(steps):
            if (k & 127) == 0 and cancelled is not None and cancelled():
                break
            mask = self.step()
            self.step_count += 1
            self.ring[self.step_count & (RING - 1)] = mask
            if mask:
                events.append((self.step_count, mask))
                spikes += bin(mask).count("1")
            if self.rec_mask and self.rec_every and self.step_count % self.rec_every == 0:
                samples.append((self.step_count, [_round_half_away(float((self.rv[j] + self.e[j] + self.v_rest)
                                                                        * F(100.0))) for j in recorded]))
        return events, samples, spikes


# --------------------------------------------------------------------------------------------- the rig
class SimRig:
    """The Nano's serial protocol on an Engine: ``send(line)`` and ``run(steps)`` as the driver's Rig does."""

    def __init__(self, dtype=np.float32):
        self.engine = Engine(dtype)
        self.lock = threading.RLock()                       # as the driver's Rig has
        self.version = "SNN_NANO 2 NMAX 16 RING 128 TERMS 64 FLOAT32 MODELS SNN PSPIN (simulated)"
        self.backend = "float64" if dtype == np.float64 else "float32"

    def send(self, line: str) -> str:
        tok = line.split()
        if not tok:
            return "ERR COMMAND"
        eng, cmd, args = self.engine, tok[0], tok[1:]
        try:
            nums = [float(a) for a in args] if cmd not in ("rec", "tset", "pinit", "mode") else []
        except ValueError:
            return "ERR ARGS"
        if cmd == "version":
            return self.version
        if cmd == "free":
            return "FREE 409"
        if cmd == "mode":
            if args == ["snn"]:
                eng.mode = 0
                eng.clear()
            elif args == ["pspin"]:
                eng.mode, eng.pnt, eng.pstate, eng.pterms_store = 1, 0, 0, {}
            else:
                return "ERR ARGS"
            return "OK"
        p_commands = ("pcfg", "tset", "tcount", "pinit", "prand", "penergy", "psweep")
        if (cmd in p_commands) != (eng.mode == 1) and cmd != "seed":
            return "ERR MODE"
        if cmd in p_commands:
            return self._pspin_command(cmd, args, nums)
        if cmd == "clear":
            eng.clear()
            return "OK"
        if cmd == "reset":
            eng.reset()
            return "OK"
        if cmd == "seed":
            if len(nums) != 1:
                return "ERR ARGS"
            eng.rng = int(nums[0]) & 0xFFFFFFFF or 1
            return "OK"
        if cmd == "cfg":
            if len(nums) != 9:
                return "ERR ARGS"
            try:
                eng.cfg(*nums)
            except ValueError:
                return "ERR RANGE"
            return (f"OK CFG {eng.n} {float(eng.dm):.7f} {float(eng.dsyn):.7f} {float(eng.cs):.7f} "
                    f"{float(eng.theta):.3f} {eng.ref_steps}")
        if cmd in ("row", "drv", "dly", "rate", "pw"):
            post = 0
            if cmd == "row":
                if not nums or not 0 <= nums[0] < NMAX:
                    return "ERR ARGS"
                post, nums = int(nums[0]), nums[1:]
            if len(nums) < 2 or not 0 <= nums[0] < NMAX or nums[0] + len(nums) - 1 > NMAX:
                return "ERR ARGS"
            first, values = int(nums[0]), nums[1:]
            for k, x in enumerate(values):
                i = first + k
                if cmd in ("row", "drv", "pw") and not -128 <= x <= 127:
                    return "ERR RANGE"
                if cmd == "dly" and not 1 <= x < RING:
                    return "ERR RANGE"
                if cmd == "rate" and not 0 <= x <= 100000:
                    return "ERR RANGE"
                if cmd == "row":
                    eng.W[post][i] = int(x)
                elif cmd == "drv":
                    eng.drv[i] = int(x)
                elif cmd == "pw":
                    eng.pw[i] = int(x)
                elif cmd == "dly":
                    eng.dly[i] = int(x)
                else:
                    eng.rate[i] = eng.F(x)
            eng.derive()
            return "OK"
        if cmd == "inj":
            if len(nums) != 2 or not 0 <= nums[0] < eng.n or not -128 <= nums[1] <= 127:
                return "ERR ARGS"
            eng.acc[int(nums[0])] += int(nums[1])
            return "OK"
        if cmd == "rec":
            if len(args) != 2:
                return "ERR ARGS"
            eng.rec_mask, eng.rec_every = int(args[0], 16) & 0xFFFF, int(args[1])
            return "OK"
        if cmd == "state":
            return f"STATE {eng.step_count} " + " ".join(
                str(_round_half_away(float((eng.y[j] + eng.e[j] + eng.v_rest) * eng.F(100.0)))) for j in range(eng.n))
        return "ERR COMMAND"

    def _pspin_command(self, cmd, args, nums) -> str:
        eng = self.engine
        n_mask = lambda: (1 << eng.pn) - 1
        if cmd == "pcfg":
            if len(nums) != 1 or not 1 <= nums[0] <= NMAX:
                return "ERR RANGE"
            eng.pn, eng.pnt, eng.pstate, eng.pterms_store = int(nums[0]), 0, 0, {}
            return "OK"
        if cmd == "tset":
            if not args:
                return "ERR ARGS"
            try:
                first, rest = int(args[0]), args[1:]
            except ValueError:
                return "ERR ARGS"
            if len(rest) < 2 or len(rest) % 2:
                return "ERR ARGS"
            for k, (m, j) in enumerate(zip(rest[0::2], rest[1::2]), start=first):
                mask, jv = int(m, 16), int(j)
                if not 0 <= k < MAXTERMS or mask == 0 or mask >> eng.pn or not -128 <= jv <= 127:
                    return "ERR RANGE"
                eng.pterms_store[k] = (mask, jv)
            return "OK"
        if cmd == "tcount":
            if len(nums) != 1 or not 0 <= nums[0] <= MAXTERMS:
                return "ERR RANGE"
            eng.pnt = int(nums[0])
            return "OK"
        if cmd == "pinit":
            if len(args) != 1:
                return "ERR ARGS"
            eng.pstate = int(args[0], 16) & n_mask()
            return "OK"
        if cmd == "prand":
            eng.pstate = eng._rnd16() & n_mask()
            return f"OK {eng.pstate:04X}"
        if cmd == "penergy":
            return f"PENERGY {eng.p_energy()} {eng.pstate:04X}"
        return "ERR COMMAND"                                  # psweep goes through SimRig.psweep

    def psweep(self, sweeps: int, t0: str, t1: str, burn: int, thin: int, cancelled=None) -> dict:
        """The p-spin sweeps; the temperatures arrive as the text of the command, parsed as the firmware parses it."""
        eng = self.engine
        if eng.mode != 1:
            raise ValueError("ERR MODE")
        out = eng.p_sweeps(int(sweeps), float(t0), float(t1), int(burn), int(thin), cancelled)
        out["us"] = out["done"] * 2500
        return out

    def run(self, steps: int, cancelled=None) -> dict:
        start = self.engine.step_count
        events, samples, spikes = self.engine.run(steps, cancelled)
        done = self.engine.step_count - start
        return dict(events=events, samples=samples, spikes=spikes, steps=done, us=done * 600, aborted=done < steps)


# ----------------------------------------------------------------------------------------- run a network
def _chunks(values, size=8):
    for first in range(0, len(values), size):
        yield first, values[first:first + size]


def _fmt(x) -> str:
    return f"{x:.9g}"


def program(net: dict, rig) -> str:
    """Send the network to a rig (everything but the stimuli and the run); returns the cfg reply."""
    def send(line):
        reply = rig.send(line)
        if reply.startswith("ERR"):
            raise NetworkError(f"the hardware refused {line.split()[0]!r}: {reply}")
        return reply

    n = net["n"]
    send("mode snn")
    send("clear")
    reply = send("cfg {n} {dt} {tm} {ts} {vr} {vz} {vt} {tr} {wl}".format(
        n=n, dt=_fmt(net["dt"]), tm=_fmt(net["tau_m"]), ts=_fmt(net["tau_s"]), vr=_fmt(net["v_rest"]),
        vz=_fmt(net["v_reset"]), vt=_fmt(net["v_th"]), tr=_fmt(net["t_ref"]), wl=_fmt(net["w_lsb"])))
    for post, row in enumerate(net["weights"]):
        if any(row):
            for first, part in _chunks(row):
                send(f"row {post} {first} " + " ".join(str(w) for w in part))
    for name, values in (("drv", net["drive"]), ("dly", net["delay_steps"]), ("rate", [_fmt(x) for x in net["rate_hz"]]),
                         ("pw", net["pw"])):
        for first, part in _chunks(list(values)):
            send(f"{name} {first} " + " ".join(str(x) for x in part))
    mask = sum(1 << i for i in net["record"])
    send(f"rec {mask:x} {net['rec_every'] if mask else 0}")
    send(f"seed {net['seed']}")
    send("reset")
    return reply


def execute(net: dict, rig, cancelled=lambda: False) -> dict:
    """Run the network and its stimuli on a rig. Returns the raw events and samples."""
    cfg_reply = program(net, rig)
    events, samples, us, spikes, done, aborted = [], [], 0, 0, 0, False
    schedule = [(step, neuron, w) for step, neuron, w in net["events"]]
    for step, neuron, w in schedule + [(net["steps"], None, None)]:
        if step > done and not aborted:
            ran = rig.run(step - done, cancelled)
            events += ran["events"]
            samples += ran["samples"]
            us, spikes, done = us + ran["us"], spikes + ran["spikes"], done + ran["steps"]
            aborted = ran["aborted"]
        if neuron is not None and not aborted:
            reply = rig.send(f"inj {neuron} {w}")
            if reply.startswith("ERR"):
                raise NetworkError(f"the hardware refused an input spike: {reply}")
    return dict(events=events, samples=samples, us=us, spikes=spikes, steps=done, aborted=aborted, cfg=cfg_reply)


def assemble(net: dict, ran: dict, backend: str) -> dict:
    """The result of `simulate`: spikes in ms, rates, membrane traces, and what the network was."""
    n, dt = net["n"], net["dt"]
    times, neurons = [], []
    counts = [0] * n
    for step, mask in ran["events"]:
        for j in range(n):
            if (mask >> j) & 1:
                times.append(round(step * dt, 6))
                neurons.append(j)
                counts[j] += 1
    sim_ms = ran["steps"] * dt
    trace = None
    if net["record"]:
        trace = {"t_ms": [round(step * dt, 6) for step, _ in ran["samples"]],
                 "v_mv": {str(j): [vals[k] / 100.0 for _, vals in ran["samples"]] for k, j in enumerate(net["record"])},
                 "note": "membrane potential before the reset, so a spike shows as a peak at threshold"}
    chip_s = ran["us"] / 1e6
    return {
        "backend": backend,
        "model": ("tau_m du/dt = -u + s + e;  tau_s ds/dt = -s;  s += w*w_lsb on a spike after its delay; "
                  "spike at u >= v_th - v_rest, then u = v_reset - v_rest for t_ref. Exact exponential steps."),
        "network": {
            "n": n, "dt_ms": dt, "tau_m_ms": net["tau_m"], "tau_s_ms": net["tau_s"], "v_rest_mv": net["v_rest"],
            "v_reset_mv": net["v_reset"], "v_th_mv": net["v_th"], "t_ref_ms": net["t_ref"], "w_lsb_mv": net["w_lsb"],
            "synapses": [[pre, post, net["weights"][post][pre]] for post in range(n) for pre in range(n)
                         if net["weights"][post][pre]],
            "drive_mv": [round(u * net["w_lsb"], 6) for u in net["drive"]],
            "delay_ms": [round((d - 1) * dt, 6) for d in net["delay_steps"]],
            "poisson_rate_hz": net["rate_hz"], "poisson_weight": net["pw"], "seed": net["seed"],
            "notes": net["notes"]},
        "steps": ran["steps"], "duration_ms": round(sim_ms, 6), "aborted": ran["aborted"],
        "spikes": {"t_ms": times, "neuron": neurons}, "counts": counts,
        "rate_hz": [round(c / (sim_ms / 1000.0), 4) if sim_ms else 0.0 for c in counts],
        "v_trace": trace,
        "run": {"chip_seconds": round(chip_s, 4), "us_per_step": round(ran["us"] / ran["steps"], 2) if ran["steps"] else None,
                "realtime_factor": round(sim_ms / 1000.0 / chip_s, 3) if chip_s else None},
    }


def simulate(params: dict, dtype=np.float64, cancelled=lambda: False) -> dict:
    """The software reference: the same network, in float64 by default, no hardware."""
    net = build_network(params)
    rig = SimRig(dtype)
    ran = execute(net, rig, cancelled)
    return assemble(net, ran, f"software reference ({'float64' if dtype == np.float64 else 'float32 mirror of the firmware'})")


# --------------------------------------------------------------------------------------------- p-spin model
PSPIN_DEFAULTS = dict(n=12, terms=[], sweeps=1000, temperature_start=1.0, temperature_end=1.0, burn_in=0, thin=0,
                      init_state=[], seed=1)


def build_pspin(p: dict) -> dict:
    """Check the parameters of a p-spin job and return what the command lines are made from. A term is
    [J, i1, i2, ...]: strength J (signed 8-bit) and the distinct spins it couples; one spin is a field, two a pair
    coupling, three the 3-spin glass. E(s) = - sum_t J_t prod s_i, s_i = +-1."""
    q = {**PSPIN_DEFAULTS, **{k: v for k, v in p.items() if v is not None}}
    n = int(q["n"])
    if not 1 <= n <= NMAX:
        raise NetworkError(f"n must be 1..{NMAX}")
    strengths = {}
    for k, term in enumerate(q["terms"]):
        if len(term) < 2:
            raise NetworkError(f"terms[{k}] = {term}: a term is [J, spin, spin, ...] with at least one spin")
        j, spins = term[0], [int(s) for s in term[1:]]
        if int(j) != j or not -128 <= j <= 127:
            raise NetworkError(f"terms[{k}] = {term}: the strength J is a signed 8-bit integer, -128..127")
        if any(s != x for s, x in zip(spins, term[1:])) or any(not 0 <= s < n for s in spins) or len(set(spins)) != len(spins):
            raise NetworkError(f"terms[{k}] = {term}: the spins must be distinct integers 0..{n - 1}")
        mask = sum(1 << s for s in spins)
        strengths[mask] = strengths.get(mask, 0) + int(j)
    for mask, j in strengths.items():
        if not -128 <= j <= 127:
            raise NetworkError(f"the terms on spins {[i for i in range(n) if mask >> i & 1]} add up to {j}: "
                               "the strength is a signed 8-bit integer")
    terms = [(mask, j) for mask, j in strengths.items() if j]
    if len(terms) > MAXTERMS:
        raise NetworkError(f"{len(terms)} terms: at most {MAXTERMS} (the memory the connection matrix leaves free)")
    sweeps, burn, thin = int(q["sweeps"]), int(q["burn_in"]), int(q["thin"])
    t0, t1 = float(q["temperature_start"]), float(q["temperature_end"])
    if sweeps < 1:
        raise NetworkError("sweeps must be at least 1")
    if not (t0 >= 0.001 and t1 >= 0.001):
        raise NetworkError("temperatures must be at least 0.001 (in units of J)")
    if burn < 0 or thin < 0:
        raise NetworkError("burn_in and thin cannot be negative")
    samples = (sweeps - burn - 1) // thin + 1 if thin and sweeps > burn else 0
    if samples > MAX_SAMPLES:
        raise NetworkError(f"{samples} samples: at most {MAX_SAMPLES}; raise thin")
    init = list(q["init_state"])
    if init and (len(init) != n or any(s not in (-1, 1) for s in init)):
        raise NetworkError(f"init_state is {n} values of +1 or -1, or empty for a random start")
    return dict(n=n, terms=terms, sweeps=sweeps, t0=t0, t1=t1, burn=burn, thin=thin, seed=int(q["seed"]),
                init=sum(1 << i for i, s in enumerate(init) if s == 1) if init else None)


def execute_pspin(net: dict, rig, cancelled=lambda: False) -> dict:
    """Send a p-spin model to a rig and run the sweeps."""
    def send(line):
        reply = rig.send(line)
        if reply.startswith("ERR"):
            raise NetworkError(f"the hardware refused {line.split()[0]!r}: {reply}")
        return reply

    send("mode pspin")
    send(f"pcfg {net['n']}")
    for first, part in _chunks(net["terms"]):
        send(f"tset {first} " + " ".join(f"{mask:x} {j}" for mask, j in part))
    send(f"tcount {len(net['terms'])}")
    send(f"seed {net['seed']}")
    if net["init"] is None:
        start = int(send("prand").split()[1], 16)
    else:
        send(f"pinit {net['init']:x}")
        start = net["init"]
    start_energy = int(send("penergy").split()[1])
    ran = rig.psweep(net["sweeps"], _fmt(net["t0"]), _fmt(net["t1"]), net["burn"], net["thin"], cancelled)
    return dict(ran, start_state=start, start_energy=start_energy)


def _spins(state: int, n: int) -> list:
    return [1 if (state >> i) & 1 else -1 for i in range(n)]


def assemble_pspin(net: dict, ran: dict, backend: str) -> dict:
    n = net["n"]
    sweeps_done = ran["done"]
    return {
        "backend": backend,
        "model": ("E(s) = - sum over terms of J * product of the spins in the term, s = +-1; Metropolis sweeps in a fixed "
                  "order at temperature T (units of J), T ramped linearly from start to end."),
        "network": {"n": n, "terms": [[j] + [i for i in range(n) if mask >> i & 1] for mask, j in net["terms"]],
                    "seed": net["seed"], "start_state": _spins(ran["start_state"], n), "start_energy": ran["start_energy"]},
        "sweeps": sweeps_done, "aborted": ran["aborted"],
        "temperature": {"start": net["t0"], "end": net["t1"]},
        "accepted_flips": ran["accepted"],
        "acceptance_rate": round(ran["accepted"] / (sweeps_done * n), 4) if sweeps_done else None,
        "best": {"energy": ran["best"], "state": _spins(ran["best_state"], n)},
        "final": {"energy": ran["energy"], "state": _spins(ran["state"], n)},
        "samples": {"sweep": [s for s, _, _ in ran["samples"]], "energy": [e for _, _, e in ran["samples"]],
                    "state": [_spins(st, n) for _, st, _ in ran["samples"]]},
        "run": {"chip_seconds": round(ran["us"] / 1e6, 4),
                "us_per_sweep": round(ran["us"] / sweeps_done, 1) if sweeps_done else None},
    }


def pspin(params: dict, dtype=np.float32, cancelled=lambda: False) -> dict:
    """The p-spin model in software: the float32 mirror of the firmware by default (same random numbers, so the same
    trajectory as the hardware), float64 for the model without rounding."""
    net = build_pspin(params)
    ran = execute_pspin(net, SimRig(dtype), cancelled)
    return assemble_pspin(net, ran, f"software mirror ({'float64' if dtype == np.float64 else 'float32, as the hardware computes'})")


def exact_pspin(params: dict, temperature: float = 1.0) -> dict:
    """Exhaustive enumeration of the 2^n states: ground state and Boltzmann averages at `temperature`."""
    net = build_pspin(params)
    n = net["n"]
    states = np.arange(1 << n, dtype=np.int64)
    neg = (~states) & ((1 << n) - 1)
    energy = np.zeros(len(states), dtype=np.int64)
    for mask, j in net["terms"]:
        x = neg & mask
        for shift in (8, 4, 2, 1):
            x = x ^ (x >> shift)
        energy -= np.where((x & 1) == 1, -j, j)
    ground = int(energy.min())
    ground_states = states[energy == ground]
    weights = np.exp(-(energy - ground) / float(temperature))
    z = weights.sum()
    levels = np.unique(energy)
    return {"n": n, "temperature": float(temperature), "ground_energy": ground, "ground_state_count": int(len(ground_states)),
            "ground_states": [_spins(int(s), n) for s in ground_states[:8]],
            "mean_energy": float((weights * energy).sum() / z),
            "energy_levels": {"energy": [int(e) for e in levels],
                              "probability": [float(weights[energy == e].sum() / z) for e in levels]}}


def random_glass(n: int, count: int, p: int, seed: int, strength: int = 9) -> list:
    """`count` distinct p-spin terms [J, i1..ip] on n spins, J = +-(1..strength): a random p-spin glass."""
    import random
    rng, seen, terms = random.Random(seed), set(), []
    while len(terms) < count:
        spins = tuple(sorted(rng.sample(range(n), p)))
        if spins not in seen:
            seen.add(spins)
            terms.append([rng.choice((-1, 1)) * rng.randint(1, strength), *spins])
    return terms


def energy_of(terms: list, spins: list) -> int:
    """E = - sum J prod s for a state given as +-1 values."""
    total = 0
    for j, *idx in terms:
        product = 1
        for i in idx:
            product *= spins[i]
        total -= j * product
    return total


# ------------------------------------------------------------------------------------------- self-test
def selftest(run, run_pspin=None, tolerance_dt: float = 1.5) -> dict:
    """Closed-form checks. `run(params)` returns an assembled spiking-network result (hardware or reference);
    `run_pspin(params)`, if given, an assembled p-spin result, which adds three checks of that model."""
    checks = []

    def add(name, expected, measured, tol, unit=""):
        checks.append(dict(name=name, expected=round(expected, 4), measured=round(measured, 4),
                           tolerance=round(tol, 4), unit=unit, passed=bool(abs(measured - expected) <= tol)))

    dt, tm, ts, theta, tref = 0.1, 20.0, 5.0, 20.0, 2.0
    # 1. Constant drive above threshold: inter-spike interval t_ref + tau_m ln(e / (e - theta)).
    e = 30.0
    r = run(dict(n=1, duration_ms=400.0, dt_ms=dt, drive_mv=[e]))
    t = r["spikes"]["t_ms"]
    isi = (t[-1] - t[1]) / (len(t) - 2) if len(t) > 2 else float("nan")
    add("firing interval, 30 mV drive", tref + tm * math.log(e / (e - theta)), isi, tolerance_dt * dt, "ms")
    # 2. Drive below threshold: no spikes, u -> e(1 - exp(-t/tau_m)).
    r = run(dict(n=1, duration_ms=100.0, dt_ms=dt, drive_mv=[15.0], record_v=[0], record_every_ms=100.0))
    add("no spikes below threshold (15 mV drive)", 0, len(r["spikes"]["t_ms"]), 0, "spikes")
    add("membrane at 100 ms, 15 mV drive", -70.0 + 15.0 * (1 - math.exp(-100.0 / tm)), r["v_trace"]["v_mv"]["0"][-1], 0.02, "mV")
    # 3. A single input spike: a jump of 10 mV in s gives u(t) = 10 ts/(tm - ts) (exp(-t/tm) - exp(-t/ts)).
    jump = 10.0
    r = run(dict(n=1, duration_ms=60.0, dt_ms=dt, stimuli=[[0.0, 0, 40]], record_v=[0], record_every_ms=dt))
    v = [x + 70.0 for x in r["v_trace"]["v_mv"]["0"]]
    psp = lambda t_ms: jump * ts / (tm - ts) * (math.exp(-t_ms / tm) - math.exp(-t_ms / ts))
    t_peak_ms = math.log(tm / ts) * ts * tm / (tm - ts)
    add("postsynaptic potential peak", psp(t_peak_ms), max(v), 0.02, "mV")
    for t_ms in (5.0, 30.0):                                  # the peak is flat; compare the waveform where it moves
        add(f"postsynaptic potential at {t_ms:g} ms", psp(t_ms), v[round(t_ms / dt) - 1], 0.02, "mV")
    # 4. Axonal delay: moving a delay from 2 ms to 8 ms moves the target's first spike by 6 ms.
    first = []
    for delay in (2.0, 8.0):
        r = run(dict(n=2, duration_ms=60.0, dt_ms=dt, w_lsb_mv=2.0, synapses=[[0, 1, 127]], delay_ms=[delay, 0.0],
                     stimuli=[[0.0, 0, 127]]))
        spikes = [(t_, j) for t_, j in zip(r["spikes"]["t_ms"], r["spikes"]["neuron"]) if j == 1]
        first.append(spikes[0][0] if spikes else float("nan"))
    add("axonal delay: shift of the target's first spike", 6.0, first[1] - first[0], tolerance_dt * dt, "ms")
    if run_pspin is not None:
        # 5-7. A 3-spin glass on 8 spins: annealing finds the exact ground state; the reported energy is the energy of the
        # reported state; and sampling at a fixed temperature gives the Boltzmann mean energy.
        terms = random_glass(8, 24, 3, seed=3)
        exact = exact_pspin(dict(n=8, terms=terms), temperature=20.0)
        r = run_pspin(dict(n=8, terms=terms, sweeps=400, temperature_start=40.0, temperature_end=1.0, seed=1))
        add("3-spin glass: annealing reaches the exact ground energy", exact["ground_energy"], r["best"]["energy"], 0, "J")
        add("3-spin glass: reported energy equals the energy of the reported state",
            energy_of(terms, r["final"]["state"]), r["final"]["energy"], 0, "J")
        r = run_pspin(dict(n=8, terms=terms, sweeps=3000, temperature_start=20.0, temperature_end=20.0, burn_in=100,
                           thin=3, seed=2))
        mean = sum(r["samples"]["energy"]) / len(r["samples"]["energy"])
        add("3-spin glass at T = 20: mean energy against the exact Boltzmann average", exact["mean_energy"], mean,
            0.08 * abs(exact["mean_energy"]) + 1.0, "J")
    return dict(passed=all(c["passed"] for c in checks), checks=checks)

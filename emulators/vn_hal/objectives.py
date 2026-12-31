"""Portable Ising objectives and a bounded local verification solver.

No Ocean dependency, credentials, device access, or remote execution.
"""
from __future__ import annotations

import argparse
from dataclasses import dataclass
import itertools
import json
import math
from pathlib import Path


@dataclass(frozen=True)
class NanoIsingModel:
    """Dense negative-Hamiltonian model for a Nano, without hardware access."""
    model: object

    def to_dict(self):
        from dataclasses import asdict
        return {"kind":"nano_ising","energy_convention":"nano_negative",**asdict(self.model),"model_sha256":self.model.sha256}


def nano_ising(flat_J, h, temperature):
    from .nano import IsingModel
    n = len(h)
    if len(flat_J) != n*n: raise ValueError("J must be a row-major N*N vector")
    return NanoIsingModel(IsingModel([flat_J[i*n:(i+1)*n] for i in range(n)],h,temperature))


def _real(value):
    try:
        if type(value) not in (int, float) or not math.isfinite(value):
            raise ValueError("Ising coefficients must be finite numbers")
        return float(value)
    except OverflowError as error:
        raise ValueError("Ising coefficient overflow") from error


def _index(value):
    value = _real(value)
    if not value.is_integer() or not 0 <= value < 64:
        raise ValueError("Spin indices must be integers between 0 and 63")
    return int(value)


@dataclass(frozen=True)
class Field:
    variable: int
    bias: float

    def __post_init__(self):
        object.__setattr__(self, "variable", _index(self.variable))
        object.__setattr__(self, "bias", _real(self.bias))


@dataclass(frozen=True)
class Coupling:
    u: int
    v: int
    bias: float

    def __post_init__(self):
        u, v = sorted((_index(self.u), _index(self.v)))
        if u == v:
            raise ValueError("Self-couplings are not supported")
        object.__setattr__(self, "u", u)
        object.__setattr__(self, "v", v)
        object.__setattr__(self, "bias", _real(self.bias))


@dataclass(frozen=True)
class IsingObjective:
    """Minimize sum(h_i*s_i) + sum(J_ij*s_i*s_j), each s_i in {-1,+1}."""
    terms: tuple

    def __post_init__(self):
        terms = tuple(self.terms)
        if not 1 <= len(terms) <= 64:
            raise ValueError("An Ising objective requires 1 to 64 terms")
        fields, couplings = {}, {}
        for term in terms:
            if isinstance(term, Field):
                if term.variable in fields:
                    raise ValueError("Duplicate field; combine coefficients explicitly")
                fields[term.variable] = term.bias
            elif isinstance(term, Coupling):
                key = (term.u, term.v)
                if key in couplings:
                    raise ValueError("Duplicate coupling; combine coefficients explicitly")
                couplings[key] = term.bias
            else:
                raise ValueError("ising() accepts only field() and coupling() terms")
        if not fields:
            raise ValueError("Declare at least one spin with field(index, bias)")
        if any(u not in fields or v not in fields for u, v in couplings):
            raise ValueError("Every coupled spin needs a field declaration, even for zero bias")
        object.__setattr__(self, "terms", tuple(
            [Field(i, h) for i, h in sorted(fields.items())] +
            [Coupling(u, v, j) for (u, v), j in sorted(couplings.items())]))

    def to_ising(self):
        """Return independent h/J dictionaries for a future Python sampler adapter."""
        return ({t.variable: t.bias for t in self.terms if isinstance(t, Field)},
                {(t.u, t.v): t.bias for t in self.terms if isinstance(t, Coupling)})

    def to_dict(self):
        h, j = self.to_ising()
        return {"kind": "ising", "schema": "vonNeuro.Ising", "schema_version": 1,
                "vartype": "SPIN", "sense": "minimize", "offset": 0.0,
                "variables": list(h),
                "linear": [{"variable": i, "bias": bias} for i, bias in h.items()],
                "quadratic": [{"u": u, "v": v, "bias": bias} for (u, v), bias in j.items()]}

    def energy(self, spins):
        h, j = self.to_ising()
        if not isinstance(spins, dict) or any(type(i) is not int for i in spins) or set(spins) != set(h):
            raise ValueError("Supply exactly the objective's integer spin indices")
        if any(type(s) not in (int, float) or s not in (-1, 1) for s in spins.values()):
            raise ValueError("Spin values must be -1 or +1")
        try:
            return _real(math.fsum([bias * spins[i] for i, bias in h.items()] +
                                  [bias * spins[u] * spins[v] for (u, v), bias in j.items()]))
        except OverflowError as error:
            raise ValueError("Ising energy overflow") from error


def solve_exact(objective):
    """Enumerate up to 12 spins, retaining every minimum (not QPU sampling)."""
    if not isinstance(objective, IsingObjective):
        raise ValueError("Expected an Ising objective")
    variables = list(objective.to_ising()[0])
    if len(variables) > 12:
        raise ValueError("Local exact verification is limited to 12 spins")
    best, minima = math.inf, []
    for values in itertools.product((-1, 1), repeat=len(variables)):
        energy = objective.energy(dict(zip(variables, values)))
        if energy < best:
            best, minima = energy, []
        if energy == best:
            minima.append(list(values))
    return {"execution": "software", "provider": "local_exact", "operation": "minimize",
            "variables": variables, "minimum_energy": best, "minimizers": minima,
            "states_evaluated": 2 ** len(variables)}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("program", type=Path)
    parser.add_argument("--inputs", default="{}", help="JSON object of VOLT input values")
    parser.add_argument("--solve", action="store_true", help="Verify the minimum locally (at most 12 spins)")
    args = parser.parse_args()
    # Import only at invocation, keeping objective data independent of the interpreter.
    from .processing import parse_process
    try:
        # When invoked with -m, processing imports the canonical module separately.
        from .objectives import IsingObjective as Objective, solve_exact as solve
        with args.program.open(encoding="utf-8") as source_file:
            program = parse_process(source_file.read(32769))
        objective = program.run(json.loads(args.inputs))
        if not isinstance(objective, Objective):
            raise ValueError("The VOLT program must return ising(...)")
        output = {"execution": "software", "source_sha256": program.source_sha256,
                  "objective": objective.to_dict()}
        if args.solve:
            output["verification"] = solve(objective)
        print(json.dumps(output, indent=2, allow_nan=False))
    except (OSError, ValueError, TypeError) as error:
        parser.exit(2, f"error: {error}\n")


if __name__ == "__main__":
    main()

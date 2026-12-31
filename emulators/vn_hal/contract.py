"""Load and enforce state-dependent capabilities from a device contract."""

from __future__ import annotations

import json
from collections.abc import Mapping
from pathlib import Path
from typing import Any


class ContractError(ValueError):
    """Raised when a backend contract is malformed or requests an unknown mode."""


def validate_contract(contract: Mapping[str, Any]) -> None:
    """Check the contract shape and ensure mode preconditions are well-formed."""
    required = {
        "schema_version",
        "backend_id",
        "maturity",
        "current_mode",
        "characterization",
        "modes",
    }
    missing = required - contract.keys()
    if missing:
        raise ContractError(f"missing contract fields: {', '.join(sorted(missing))}")
    if contract["schema_version"] != 1:
        raise ContractError("unsupported contract schema_version")
    if contract["maturity"] not in {"A0", "A1", "A2", "A3", "A4", "A5"}:
        raise ContractError("maturity must be between A0 and A5")

    characterization = contract["characterization"]
    modes = contract["modes"]
    if not isinstance(characterization, Mapping) or not isinstance(modes, list):
        raise ContractError("characterization must be an object and modes an array")

    names: set[str] = set()
    for mode in modes:
        if not isinstance(mode, Mapping):
            raise ContractError("each mode must be an object")
        name = mode.get("name")
        capabilities = mode.get("capabilities")
        requires = mode.get("requires", [])
        if not isinstance(name, str) or not name or name in names:
            raise ContractError("mode names must be non-empty and unique")
        if not isinstance(capabilities, list) or not all(
            isinstance(capability, str) for capability in capabilities
        ):
            raise ContractError(f"mode {name!r} capabilities must be strings")
        if not isinstance(requires, list) or not all(
            isinstance(requirement, str) for requirement in requires
        ):
            raise ContractError(f"mode {name!r} requirements must be strings")
        unknown = set(requires) - characterization.keys()
        if unknown:
            raise ContractError(
                f"mode {name!r} has unknown prerequisites: {', '.join(sorted(unknown))}"
            )
        names.add(name)

    if contract["current_mode"] not in names:
        raise ContractError("current_mode does not name a declared mode")


def load_contract(path: str | Path) -> dict[str, Any]:
    """Read and validate a JSON device contract."""
    try:
        with Path(path).open(encoding="utf-8") as contract_file:
            contract = json.load(contract_file)
    except (OSError, json.JSONDecodeError) as error:
        raise ContractError(f"cannot load device contract: {error}") from error
    if not isinstance(contract, dict):
        raise ContractError("contract root must be a JSON object")
    validate_contract(contract)
    return contract


def available_capabilities(
    contract: Mapping[str, Any], mode_name: str | None = None
) -> frozenset[str]:
    """Return only operations whose declared characterization is complete."""
    validate_contract(contract)
    selected_mode = mode_name or contract["current_mode"]
    mode = next(
        (item for item in contract["modes"] if item["name"] == selected_mode),
        None,
    )
    if mode is None:
        raise ContractError(f"unknown device mode: {selected_mode}")

    characterization = contract["characterization"]
    if not all(characterization.get(item) is True for item in mode.get("requires", [])):
        return frozenset()
    return frozenset(mode["capabilities"])
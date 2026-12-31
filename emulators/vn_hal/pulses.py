"""Compile voltage/duration steps to one bounded waveform table, without hardware."""
from __future__ import annotations

import math
from dataclasses import dataclass


@dataclass(frozen=True)
class Pulse:
    voltage_v: float
    duration_s: float

    def __post_init__(self):
        for value in (self.voltage_v, self.duration_s):
            if isinstance(value, bool) or not isinstance(value, (int, float)) or not math.isfinite(value):
                raise ValueError("Pulse voltage and duration must be finite numbers")
        if self.duration_s <= 0:
            raise ValueError("Pulse duration must be positive")


@dataclass(frozen=True)
class CompiledPulses:
    samples_v: tuple[float, ...]
    segment_samples: tuple[int, ...]
    duration_s: float

    @property
    def sample_interval_s(self):
        return self.duration_s / len(self.samples_v)

    @property
    def segment_durations_s(self):
        return tuple(count * self.sample_interval_s for count in self.segment_samples)


@dataclass(frozen=True)
class PulseSequence:
    """Ordered constant-voltage steps, including explicit zero-volt gaps."""
    steps: tuple[Pulse, ...]

    def __post_init__(self):
        object.__setattr__(self, "steps", tuple(self.steps))
        if not self.steps or not all(isinstance(step, Pulse) for step in self.steps):
            raise ValueError("A sequence needs at least one Pulse")
        try:
            duration = math.fsum(step.duration_s for step in self.steps)
        except OverflowError as error:
            raise ValueError("Sequence duration overflow") from error
        if not math.isfinite(duration):
            raise ValueError("Sequence duration must be finite")

    @property
    def duration_s(self):
        return math.fsum(step.duration_s for step in self.steps)

    def compile(self, sample_count=4096) -> CompiledPulses:
        """Round cumulative boundaries to the nearest grid point (ties round up).

        This keeps total duration fixed. Each boundary error is <= half a grid
        interval; an individual dwell can differ by up to one interval. Reject
        steps that vanish. The million-sample cap bounds host allocation.
        """
        if type(sample_count) is not int or not 2 <= sample_count <= 1_000_000:
            raise ValueError("sample_count must be an integer between 2 and 1000000")
        if len(self.steps) > sample_count:
            raise ValueError("More steps than samples; increase sample_count or split the sequence")
        duration = self.duration_s
        elapsed, previous = 0.0, 0
        samples, counts = [], []
        for index, step in enumerate(self.steps):
            elapsed += step.duration_s
            boundary = (sample_count if index == len(self.steps) - 1 else
                        min(sample_count, math.floor(elapsed / duration * sample_count + 0.5)))
            count = boundary - previous
            if count <= 0:
                raise ValueError(f"Step {index} disappears on this grid; increase sample_count "
                                 "or lengthen the step")
            counts.append(count)
            samples.extend([float(step.voltage_v)] * count)
            previous = boundary
        return CompiledPulses(tuple(samples), tuple(counts), duration)

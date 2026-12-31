"""Bounded framed transport for host-acquired samples and device observations."""

from __future__ import annotations

import math
import struct
from dataclasses import dataclass
from enum import IntEnum
from typing import Sequence


MAGIC = b"VN"
VERSION = 1
MAX_PAYLOAD_BYTES = 128
_HEADER = struct.Struct("<2sBBIHH")
_CRC = struct.Struct("<H")
_FLOAT = struct.Struct("<f")


class ProtocolError(ValueError):
    """Raised when a serial frame is malformed or outside protocol limits."""


class FrameKind(IntEnum):
    SAMPLE_BLOCK = 1
    OBSERVATION = 2
    FAULT = 3
    END = 4


@dataclass(frozen=True)
class Frame:
    kind: FrameKind
    request_id: int
    sequence: int
    payload: bytes


def _crc16(data: bytes) -> int:
    """CRC-16/CCITT-FALSE, used for accidental transport-error detection."""
    crc = 0xFFFF
    for byte in data:
        crc ^= byte << 8
        for _ in range(8):
            crc = ((crc << 1) ^ 0x1021) & 0xFFFF if crc & 0x8000 else (crc << 1) & 0xFFFF
    return crc


def encode_frame(frame: Frame) -> bytes:
    if not 0 <= frame.request_id <= 0xFFFFFFFF:
        raise ProtocolError("request_id must fit uint32")
    if not 0 <= frame.sequence <= 0xFFFF:
        raise ProtocolError("sequence must fit uint16")
    if len(frame.payload) > MAX_PAYLOAD_BYTES:
        raise ProtocolError(f"payload exceeds {MAX_PAYLOAD_BYTES} bytes")

    header = _HEADER.pack(
        MAGIC, VERSION, int(frame.kind), frame.request_id, frame.sequence, len(frame.payload)
    )
    body = header + frame.payload
    return body + _CRC.pack(_crc16(body))


def decode_frame(data: bytes) -> Frame:
    if len(data) < _HEADER.size + _CRC.size:
        raise ProtocolError("frame is shorter than its header and checksum")

    magic, version, raw_kind, request_id, sequence, payload_length = _HEADER.unpack_from(data)
    if magic != MAGIC:
        raise ProtocolError("invalid frame magic")
    if version != VERSION:
        raise ProtocolError(f"unsupported protocol version: {version}")
    if payload_length > MAX_PAYLOAD_BYTES:
        raise ProtocolError(f"payload exceeds {MAX_PAYLOAD_BYTES} bytes")
    expected_length = _HEADER.size + payload_length + _CRC.size
    if len(data) != expected_length:
        raise ProtocolError("frame length does not match payload length")
    expected_crc = _CRC.unpack_from(data, expected_length - _CRC.size)[0]
    if _crc16(data[:-_CRC.size]) != expected_crc:
        raise ProtocolError("frame checksum mismatch")
    try:
        kind = FrameKind(raw_kind)
    except ValueError as error:
        raise ProtocolError(f"unknown frame kind: {raw_kind}") from error

    return Frame(
        kind=kind,
        request_id=request_id,
        sequence=sequence,
        payload=data[_HEADER.size : -_CRC.size],
    )


def encode_sample_block(
    request_id: int, sequence: int, samples: Sequence[Sequence[float]]
) -> bytes:
    if not samples:
        raise ProtocolError("sample block cannot be empty")
    channel_count = len(samples[0])
    if not 1 <= channel_count <= 8:
        raise ProtocolError("sample blocks must contain between 1 and 8 channels")
    if any(len(sample) != channel_count for sample in samples):
        raise ProtocolError("all samples in a block must have the same channel count")
    if 1 + len(samples) * channel_count * _FLOAT.size > MAX_PAYLOAD_BYTES:
        raise ProtocolError("sample block exceeds the bounded payload size")

    payload = bytearray((channel_count,))
    for sample in samples:
        for value in sample:
            if not math.isfinite(value):
                raise ProtocolError("sample values must be finite")
            payload.extend(_FLOAT.pack(value))
    return encode_frame(Frame(FrameKind.SAMPLE_BLOCK, request_id, sequence, bytes(payload)))


def decode_sample_block(frame: Frame) -> tuple[tuple[float, ...], ...]:
    if frame.kind is not FrameKind.SAMPLE_BLOCK:
        raise ProtocolError("frame is not a sample block")
    if not frame.payload:
        raise ProtocolError("sample block is missing its channel count")
    channel_count = frame.payload[0]
    if not 1 <= channel_count <= 8:
        raise ProtocolError("invalid sample channel count")
    sample_width = channel_count * _FLOAT.size
    sample_data = frame.payload[1:]
    if not sample_data or len(sample_data) % sample_width:
        raise ProtocolError("sample payload is not aligned to its channel count")

    values = struct.iter_unpack("<f", sample_data)
    flat_samples = tuple(value[0] for value in values)
    if not all(math.isfinite(value) for value in flat_samples):
        raise ProtocolError("sample values must be finite")
    return tuple(
        tuple(flat_samples[index : index + channel_count])
        for index in range(0, len(flat_samples), channel_count)
    )
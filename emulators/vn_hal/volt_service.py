"""Loopback-only, software-only VOLT processing bridge for Godot."""
from __future__ import annotations
import argparse
from dataclasses import asdict
import hashlib
from http.server import BaseHTTPRequestHandler, HTTPServer
import json
from pathlib import Path
import re

from .processing import parse_process
from .pulses import Pulse, PulseSequence
from .backends import available_backends, configure_backend, emulate
from .volt import VoltError
from .objectives import IsingObjective, NanoIsingModel

DEFAULT_PROGRAMS = Path(__file__).resolve().parents[1] / "programs" / "processing"


class Processor:
    def __init__(self, directory=DEFAULT_PROGRAMS):
        self.directory = Path(directory).resolve()
        self.cache = {}

    def execute(self, request):
        """VOLT pulse preparation -> emulator -> optional VOLT reduction."""
        if not isinstance(request, dict) or set(request) - {
                "request_id", "backend", "preprocess", "postprocess", "sample_count", "state"}:
            raise VoltError("Invalid pipeline request fields")
        config = configure_backend(request.get("backend"))
        stages = {}
        for name in ("preprocess", "postprocess"):
            stage = request.get(name)
            if stage is None and name == "postprocess":
                continue
            if not isinstance(stage, dict) or set(stage) != {"program", "inputs"} or not isinstance(stage["inputs"], dict):
                raise VoltError(f"{name} requires program and inputs")
            stages[name] = stage
        if "samples" in stages.get("postprocess", {}).get("inputs", {}):
            raise VoltError("Postprocessing samples come from the backend, not caller inputs")
        pre = self.process({**stages["preprocess"], "request_id": request.get("request_id")})
        if pre["result"]["kind"] != "pulses":
            raise VoltError("Preprocessing must return a pulse sequence")
        sequence = PulseSequence(tuple(Pulse(**step) for step in pre["result"]["steps"]))
        data = emulate(sequence, config, request.get("sample_count", 256), request.get("state"))
        provenance = {"preprocess": {"program": pre["program"], "source_sha256": pre["source_sha256"]}}
        observation = data["observation"]
        sample_key, sample_unit = {
            "resistance_trace": ("samples_ohm", "ohm"),
            "voltage_trace": ("samples_v", "V"),
            "spike_features": ("features", "dimensionless"),
        }[observation["kind"]]
        samples = observation[sample_key]
        result = {"kind": "vector", "values": samples}
        if "postprocess" in stages:
            post = stages["postprocess"]
            reduced = self.process({"request_id": request["request_id"], "program": post["program"],
                                    "inputs": {**post["inputs"], "samples": samples}})
            result = reduced["result"]
            provenance["postprocess"] = {"program": reduced["program"], "source_sha256": reduced["source_sha256"]}
        return {"ok": True, "request_id": request["request_id"], "execution": "emulated",
                **data, "processing": provenance, "postprocess_input_unit": sample_unit, "result": result}

    def process(self, request):
        if not isinstance(request, dict):
            raise VoltError("Request must be an object")
        name = request.get("program", "")
        if not isinstance(name, str) or not re.fullmatch(r"[A-Za-z_][A-Za-z_0-9]{0,63}", name):
            raise VoltError("Invalid processing program name")
        identifier = request.get("request_id")
        if type(identifier) is not int or not 0 <= identifier <= 2**53 - 1:
            raise VoltError("request_id must be a nonnegative integer")
        path = (self.directory / (name + ".volt")).resolve()
        if path.parent != self.directory:
            raise VoltError("Program must be inside the processing directory")
        try:
            with path.open("rb") as source_file:
                raw = source_file.read(32769)
            if len(raw) > 32768:
                raise VoltError("Processing source exceeds 32 KiB")
            source = raw.decode("utf-8")
        except (OSError, UnicodeError) as error:
            raise VoltError(f"Cannot read processing program {name}") from error
        digest = hashlib.sha256(raw).hexdigest()
        if name not in self.cache or self.cache[name].source_sha256 != digest:
            # Invalid edits fail visibly; do not silently execute the previous version.
            compiled = parse_process(source)
            if len(self.cache) >= 128:
                self.cache.clear()
            self.cache[name] = compiled
        result = self.cache[name].run(request.get("inputs"))
        if isinstance(result, PulseSequence):
            data = {"kind": "pulses", "steps": [asdict(step) for step in result.steps],
                    "duration_s": result.duration_s}
        elif isinstance(result, (IsingObjective,NanoIsingModel)):
            data = result.to_dict()
        elif isinstance(result, tuple):
            data = {"kind": "vector", "values": result}
        else:
            data = {"kind": "scalar", "value": result}
        return {"ok": True, "request_id": identifier, "execution": "software",
                "program": name, "source_sha256": digest, "result": data}


def make_server(port=8765, directory=DEFAULT_PROGRAMS):
    processor = Processor(directory)

    class Handler(BaseHTTPRequestHandler):
        def log_message(self, format, *args):
            pass

        def setup(self):
            super().setup()
            self.connection.settimeout(3)

        def reply(self, status, data):
            body = json.dumps(data, allow_nan=False).encode()
            self.send_response(status)
            self.send_header("Content-Type", "application/json")
            self.send_header("Content-Length", str(len(body)))
            self.end_headers()
            try:
                self.wfile.write(body)
            except (BrokenPipeError, ConnectionResetError):
                pass

        def do_GET(self):
            if self.path == "/health":
                self.reply(200, {"ok": True, "execution": "software",
                                 "backends": available_backends(),
                                 "programs": sorted(p.stem for p in processor.directory.glob("*.volt"))})
            else:
                self.reply(404, {"ok": False, "error": "Unknown endpoint"})

        def do_POST(self):
            if self.path not in ("/process", "/execute"):
                self.reply(404, {"ok": False, "error": "Unknown endpoint"})
                return
            try:
                size = int(self.headers.get("Content-Length", "0"))
                if not 0 < size <= 262144:
                    raise VoltError("Request body must be between 1 and 262144 bytes")
                request = json.loads(self.rfile.read(size))
                result = processor.execute(request) if self.path == "/execute" else processor.process(request)
            except (ValueError, TypeError, OverflowError, RecursionError, TimeoutError) as error:
                self.reply(422, {"ok": False, "error": str(error)[:500], "execution": "none"})
                return
            self.reply(200, result)

    class EmulatorServer(HTTPServer):
        # A level can submit one measurement per enemy at the same instant.
        # Queue those connections instead of dropping all but the default five;
        # computation stays serial and each client still bounds its own timeout.
        request_queue_size = 64

    return EmulatorServer(("127.0.0.1", port), Handler)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--port", type=int, default=8765)
    parser.add_argument("--programs", type=Path, default=DEFAULT_PROGRAMS)
    args = parser.parse_args()
    with make_server(args.port, args.programs) as server:
        print(f"VOLT processing: http://127.0.0.1:{server.server_port} (software only)", flush=True)
        print(f"Editing {args.programs}/*.volt reloads the next call.", flush=True)
        try:
            server.serve_forever()
        except KeyboardInterrupt:
            pass


if __name__ == "__main__":
    main()

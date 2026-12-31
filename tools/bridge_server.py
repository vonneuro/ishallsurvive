"""Reference hardware bridge for I Shall Survive (Python 3.8+, standard library only).

The desktop game, started with ISHALLSURVIVE_BRIDGE=http://127.0.0.1:8795/decide, POSTs one JSON
request per enemy in the "Hardware (coprocessor)" AI mode (see scripts/http_bridge.gd):

    {"enemy": 3, "request_id": 41, "position": [x, y], "player_offset": [dx, dy],
     "bounds": [left, right], "normalized_offset": [dx / range, dy / range]}

Answer {"command": c} with c in [-1, 1]: -1 runs left at full speed, +1 right, 0 stands still.
Replace decide() with your device: an FPGA over UART, a microcontroller, an SNN board, an analog
circuit read by a DAQ. Keep each call fast: an answer later than the enemy's Hardware Timeout
(0.5 s by default) is dropped, and the game asks again every Hardware Interval (0.1 s).

    python tools/bridge_server.py [--port 8795]
"""
import argparse
import json
import math
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer


def decide(request):
    """The enemy's move. This default chases Francis; put your hardware here.

    Example with an FPGA on a serial port (pip install pyserial):

        import serial
        link = serial.Serial("COM5", 115200, timeout=0.2)   # open once, outside decide()

        def decide(request):
            dx = request["normalized_offset"][0]                 # about -1..1 inside detection range
            link.write(bytes([int(max(-1, min(1, dx)) * 127) & 0xFF]))
            reply = link.read(1)                                 # one signed byte back
            if not reply:
                return None                                      # no answer: the game tracks Francis
            return int.from_bytes(reply, "little", signed=True) / 127
    """
    dx = request["normalized_offset"][0]
    return math.tanh(3 * dx)


class Handler(BaseHTTPRequestHandler):
    def do_POST(self):
        try:
            length = int(self.headers.get("Content-Length", 0))
            request = json.loads(self.rfile.read(length))
            command = decide(request)
        except Exception as error:  # a broken request or decide() must not stop the server
            self.send_error(500, str(error))
            return
        if command is None or not math.isfinite(command):
            self.send_error(503, "no answer")
            return
        body = json.dumps({"command": max(-1.0, min(1.0, float(command)))}).encode()
        self.send_response(200)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def log_message(self, *args):
        pass


def main():
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--port", type=int, default=8795)
    port = parser.parse_args().port
    print(f"I Shall Survive bridge on http://127.0.0.1:{port}/decide (Ctrl+C stops)")
    ThreadingHTTPServer(("127.0.0.1", port), Handler).serve_forever()


if __name__ == "__main__":
    main()

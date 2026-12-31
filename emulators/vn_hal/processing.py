"""VOLT processing profile: bounded pulse encoding and sampled-data transforms.

Interprets a validated AST, never Python eval/exec. No hardware operations here.
"""
from __future__ import annotations
import hashlib
import math
import re
from dataclasses import dataclass

from .volt import VoltError
from .pulses import Pulse, PulseSequence
from .objectives import Field, Coupling, IsingObjective, NanoIsingModel, nano_ising

TOKEN = re.compile(r"\s+|//[^\n]*|(?:\d+(?:\.\d*)?|\.\d+)(?:[eE][+-]?\d+)?|[A-Za-z_][A-Za-z_0-9]*|==|!=|<=|>=|&&|\|\||[{}():;,=+*/%<>!\-]")
FUNCTIONS = {"abs": (1, abs), "sign": (1, lambda x: float((x > 0) - (x < 0))),
             "min": (2, min), "max": (2, max), "sin": (1, math.sin),
             "cos": (1, math.cos), "exp": (1, math.exp),
             "clamp": (3, lambda x, low, high: max(low, min(high, x)))}
PRIORITY = {"||": 1, "&&": 2, "==": 3, "!=": 3, "<": 4, ">": 4, "<=": 4,
            ">=": 4, "+": 5, "-": 5, "*": 6, "/": 6, "%": 6}
FUNCTIONS.update({
    "mean": (1, lambda values: math.fsum(values) / len(values)),
    "last": (1, lambda values: values[-1]),
    "rms": (1, lambda values: math.sqrt(math.fsum(x * x for x in values) / len(values))),
    "pulse": (2, Pulse),
    "pulses": (-1, lambda *steps: PulseSequence(steps)),
    "field": (2, Field),
    "coupling": (3, Coupling),
    "ising": (-1, lambda *terms: IsingObjective(terms)),
    "nano_ising": (3, nano_ising),
})


def checked(value):
    if isinstance(value, (Pulse, PulseSequence, Field, Coupling, IsingObjective, NanoIsingModel)):
        return value
    if isinstance(value, (tuple, list)):
        if not 1 <= len(value) <= 8192:
            raise VoltError("Vectors need between 1 and 8192 values")
        return tuple(finite(item) for item in value)
    return finite(value)


def finite(value):
    if isinstance(value, bool) or not isinstance(value, (float, int)):
        raise VoltError("Expected a real number")
    try:
        result = float(value)
    except (ValueError, OverflowError) as error:
        raise VoltError("Invalid real number") from error
    if not math.isfinite(result):
        raise VoltError("Nonfinite value in processing")
    return result


class Parser:
    def __init__(self, source):
        if len(source) > 32768:
            raise VoltError("Processing source exceeds 32 KiB")
        self.source, self.tokens = source, []
        offset = 0
        while offset < len(source):
            match = TOKEN.match(source, offset)
            if not match:
                raise VoltError(f"Unexpected character at line {source.count(chr(10), 0, offset) + 1}")
            word = match.group()
            if not word.isspace() and not word.startswith("//"):
                self.tokens.append((word, offset))
            offset = match.end()
        if len(self.tokens) > 2048:
            raise VoltError("Process exceeds 2048 tokens")
        self.tokens.append(("<eof>", len(source)))
        self.i = 0

    def peek(self):
        return self.tokens[self.i][0]

    def take(self):
        word = self.peek()
        self.i += 1
        return word

    def error(self, message):
        line = self.source.count("\n", 0, self.tokens[self.i][1]) + 1
        raise VoltError(f"line {line}: {message}")

    def expect(self, word):
        if self.peek() != word:
            self.error(f"Expected {word!r}, found {self.peek()!r}")
        return self.take()

    def name(self):
        if not re.fullmatch(r"[A-Za-z_][A-Za-z_0-9]*", self.peek()):
            self.error("Expected a name")
        return self.take()

    def expression(self, minimum=0, depth=0):
        if depth > 40:
            self.error("Expression nesting limit exceeded")
        token = self.peek()
        if token in ("-", "+", "!"):
            self.take()
            result = ["unary", token, self.expression(7, depth + 1)]
        elif token == "(":
            self.take()
            result = self.expression(0, depth + 1)
            self.expect(")")
        elif token[0].isdigit() or token[0] == ".":
            result = ["number", finite(float(self.take()))]
        else:
            name = self.name()
            if self.peek() == "(":
                self.take()
                args = []
                if self.peek() != ")":
                    while True:
                        args.append(self.expression(0, depth + 1))
                        if self.peek() != ",":
                            break
                        self.take()
                self.expect(")")
                if name not in FUNCTIONS or (FUNCTIONS[name][0] != -1 and len(args) != FUNCTIONS[name][0]) or len(args) > 64:
                    self.error(f"Unknown function or wrong argument count: {name}")
                result = ["call", name, args]
            else:
                result = ["name", name]
        while self.peek() in PRIORITY and PRIORITY[self.peek()] >= minimum:
            operator = self.take()
            result = ["binary", operator, result, self.expression(PRIORITY[operator] + 1, depth + 1)]
        return result

    def block(self, depth=0):
        if depth > 16:
            self.error("Block nesting limit exceeded")
        self.expect("{")
        body = []
        while self.peek() != "}":
            token = self.take()
            if token == "if":
                self.expect("(")
                condition = self.expression()
                self.expect(")")
                yes = self.block(depth + 1)
                no = []
                if self.peek() == "else":
                    self.take()
                    no = self.block(depth + 1)
                body.append(["if", condition, yes, no])
            elif token == "let":
                name = self.name()
                self.expect(":")
                self.expect("real")
                self.expect("=")
                body.append([token, name, self.expression()])
                self.expect(";")
            elif token == "return":
                body.append(["return", self.expression()])
                self.expect(";")
            elif re.fullmatch(r"[A-Za-z_][A-Za-z_0-9]*", token):
                self.expect("=")
                body.append(["assign", token, self.expression()])
                self.expect(";")
            else:
                self.error("Expected let, if, assignment, or return")
        self.expect("}")
        return body

    def parse(self):
        self.expect("process")
        name = self.name()
        self.expect("(")
        parameters = []
        types = {}
        if self.peek() != ")":
            while True:
                parameter = self.name()
                if parameter in parameters:
                    self.error("Duplicate parameter")
                self.expect(":")
                value_type = self.take()
                if value_type not in ("real", "vector"):
                    self.error("Parameter type must be real or vector")
                parameters.append(parameter)
                types[parameter] = value_type
                if self.peek() != ",":
                    break
                self.take()
        self.expect(")")
        body = self.block()
        self.expect("<eof>")
        if not body or body[-1][0] != "return":
            raise VoltError("Process must end with a return statement")
        validate(body, set(parameters), set(parameters))
        return Process(name, types, body, hashlib.sha256(self.source.encode()).hexdigest())


def validate_expression(expr, names, depth=0):
    if depth > 80:
        raise VoltError("Expression nesting limit exceeded")
    kind = expr[0]
    if kind == "name" and expr[1] not in names:
        raise VoltError(f"Unknown name: {expr[1]}")
    children = (expr[2:] if kind in ("unary", "binary") else expr[2] if kind == "call" else [])
    for child in children:
        validate_expression(child, names, depth + 1)


def validate(body, names, parameters, depth=0):
    for statement in body:
        kind = statement[0]
        if kind == "if":
            validate_expression(statement[1], names)
            validate(statement[2], names.copy(), parameters, depth + 1)
            validate(statement[3], names.copy(), parameters, depth + 1)
        elif kind == "return":
            validate_expression(statement[1], names)
        else:
            _, name, expr = statement
            if kind == "let":
                if name in names:
                    raise VoltError(f"Duplicate name: {name}")
                validate_expression(expr, names)
                names.add(name)
            else:
                if name not in names or name in parameters:
                    raise VoltError(f"Cannot assign to {name}")
                validate_expression(expr, names)


def evaluate(expr, values):
    kind = expr[0]
    if kind == "number":
        return expr[1]
    if kind == "name":
        return values[expr[1]]
    if kind == "call":
        return checked(FUNCTIONS[expr[1]][1](*(evaluate(x, values) for x in expr[2])))
    left = finite(evaluate(expr[2], values))
    operator = expr[1]
    if kind == "unary":
        return {"-": lambda: -left, "+": lambda: left, "!": lambda: float(not left)}[operator]()
    if operator == "&&" and not left:
        return 0.0
    if operator == "||" and left:
        return 1.0
    right = finite(evaluate(expr[3], values))
    operations = {"+": lambda: left + right, "-": lambda: left - right, "*": lambda: left * right,
                  "/": lambda: left / right, "%": lambda: left % right,
                  "<": lambda: float(left < right), ">": lambda: float(left > right),
                  "<=": lambda: float(left <= right), ">=": lambda: float(left >= right),
                  "==": lambda: float(left == right), "!=": lambda: float(left != right),
                  "&&": lambda: float(bool(right)), "||": lambda: float(bool(right))}
    return finite(operations[operator]())


def execute(body, values):
    for statement in body:
        kind = statement[0]
        if kind == "return":
            return evaluate(statement[1], values)
        if kind == "if":
            branch = statement[2] if finite(evaluate(statement[1], values)) else statement[3]
            # Block locals don't escape; assignments to existing names do.
            inner = values.copy()
            result = execute(branch, inner)
            for name in values:
                values[name] = inner[name]
            if result is not None:
                return result
        else:
            values[statement[1]] = finite(evaluate(statement[2], values))
    return None


@dataclass(frozen=True)
class Process:
    name: str
    parameters: dict[str, str]
    body: list
    source_sha256: str

    def graph(self):
        return {"schema": "vonNeuro.VNG.Process", "schema_version": 1,
                "language": {"name": "VOLT", "profile": "processing", "version": "0.1"},
                "program": self.name, "parameters": self.parameters, "body": self.body,
                "provenance": {"source_sha256": self.source_sha256}}

    def run(self, inputs):
        """Pure computation. No device access, enemy state, or side effects."""
        if not isinstance(inputs, dict) or set(inputs) != set(self.parameters):
            raise VoltError("Input names must match process parameters")
        values = {}
        for name, kind in self.parameters.items():
            value = inputs[name]
            if kind == "vector" and not isinstance(value, (tuple, list)):
                raise VoltError(f"{name} must be a vector")
            values[name] = checked(value) if kind == "vector" else finite(value)
        try:
            result = checked(execute(self.body, values))
            if isinstance(result, (Field, Coupling)):
                raise VoltError("Return a complete ising(...) objective, not a bare term")
            return PulseSequence((result,)) if isinstance(result, Pulse) else result
        except (ArithmeticError, ValueError, KeyError, TypeError) as error:
            raise VoltError(f"Process {self.name}: {error}") from error


def parse_process(source):
    return Parser(source).parse()

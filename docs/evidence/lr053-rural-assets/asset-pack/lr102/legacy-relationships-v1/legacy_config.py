#!/usr/bin/env python3
"""Bounded, non-executable recognizer for the #90 LivingWorld ConfigFile subset."""
from __future__ import annotations

import base64
import json
import math
import re
import struct
from dataclasses import dataclass
from decimal import Decimal, InvalidOperation
from hashlib import sha256

PEOPLE = ("farzona", "daler", "manizha", "kamol", "nilufar", "firuz")
MAX_CONFIG = 262_144
MAX_NODES = 12_288
MAX_DEPTH = 14
MAX_RECORDS = 128
MAX_SECTIONS = 128
MAX_TOKEN = 1024
MAX_OPAQUE_BYTES = 65_536
NUM = re.compile(r"-?(?:0|[1-9][0-9]*)(?:\.[0-9]+)?(?:[eE][+-]?[0-9]+)?")
BARE_KEY = re.compile(r"[A-Za-z0-9_.:/-]{1,96}")
META_KEY = re.compile(r"[A-Za-z0-9_.:/-]{1,96}")
HEX = frozenset("0123456789abcdefABCDEF")


class Refusal(ValueError):
    """Safe reason code only. Do not reproduce any private payload values."""


def need(ok: bool, code: str) -> None:
    if not ok:
        raise Refusal(code)


def exact_float(token: str) -> tuple[str, str]:
    """Return exact lexeme and IEEE-754 binary64 in big-endian hex."""
    need(type(token) is str and len(token) <= 96 and NUM.fullmatch(token) is not None, "bad_relationship_float")
    need("." in token or "e" in token.lower(), "relationship_requires_float_token")
    try:
        decimal = Decimal(token)
        value = float(token)
        need(decimal.is_finite() and Decimal("-1") <= decimal <= Decimal("1") and math.isfinite(value),
             "relationship_outside_stock_range")
        need(decimal.is_zero() or value != 0.0, "relationship_float_underflow")
    except (InvalidOperation, OverflowError):
        raise Refusal("bad_relationship_float") from None
    return token, struct.pack(">d", value).hex()


@dataclass(frozen=True)
class Legacy:
    rows: tuple[tuple[str, str, str], ...]  # stable actor, original lexeme, IEEE-754 bits
    opaque: tuple[tuple[str, str, str], ...]  # section, key, exact assignment UTF-8 bytes (base64)
    source_sha256: str
    source_size: int


class Config:
    def __init__(self, raw: bytes):
        need(type(raw) is bytes and 0 < len(raw) <= MAX_CONFIG, "legacy_size_outside_bound")
        need(raw.endswith(b"\n") and b"\0" not in raw, "truncated_or_nul_legacy")
        try:
            self.text = raw.decode("utf-8", "strict")
        except UnicodeDecodeError:
            raise Refusal("invalid_legacy_utf8") from None
        need(not self.text.startswith("\ufeff"), "unsupported_legacy_bom")
        self.i = 0
        self.nodes = 0
        self.raw = raw

    def peek(self) -> str:
        return "" if self.i >= len(self.text) else self.text[self.i]

    def eat(self, ch: str) -> None:
        need(self.peek() == ch, "truncated_or_invalid_legacy_syntax")
        self.i += 1

    def spaces(self, *, vertical: bool = False) -> None:
        while self.i < len(self.text) and self.text[self.i] in (" \t\r\n" if vertical else " \t"):
            self.i += 1

    def eol(self) -> None:
        self.spaces()
        if self.peek() == ";":
            n = self.text.find("\n", self.i)
            need(n >= 0, "truncated_legacy_comment")
            self.i = n
        if self.peek() == "\r":
            self.i += 1
        self.eat("\n")

    def string(self) -> str:
        self.eat('"')
        result: list[str] = []
        while self.peek():
            char = self.peek()
            self.i += 1
            if char == '"':
                return "".join(result)
            if char == "\\":
                esc = self.peek()
                need(bool(esc), "truncated_legacy_string")
                self.i += 1
                if esc in ('"', "\\", "/", "b", "t", "n", "f", "r"):
                    char = {'"':'"', "\\":"\\", "/":"/", "b":"\b", "t":"\t", "n":"\n", "f":"\f", "r":"\r"}[esc]
                elif esc in ("u","U"):
                    length = 4 if esc == "u" else 6
                    unit = self.text[self.i:self.i+length]
                    need(len(unit) == length and all(c in HEX for c in unit), "invalid_legacy_escape")
                    cp = int(unit, 16)
                    self.i += length
                    need(0 < cp <= 0x10FFFF and not 0xD800 <= cp <= 0xDFFF, "unsupported_legacy_unicode_escape")
                    char = chr(cp)
                else:
                    raise Refusal("unsupported_legacy_escape")
            else:
                need(ord(char) >= 32 or char in ("\t","\r","\n"), "legacy_control_character")
            result.append(char)
            need(len(result) <= 8192, "legacy_string_too_large")
        raise Refusal("truncated_legacy_string")

    def field_key(self) -> str:
        if self.peek() == '"':
            key = self.string()
        else:
            hit = BARE_KEY.match(self.text, self.i)
            need(hit is not None, "unsupported_legacy_key")
            key = hit.group()
            self.i = hit.end()
        need(0 < len(key) <= MAX_TOKEN and all(ord(char) >= 32 for char in key), "invalid_legacy_key")
        return key

    def value(self, depth: int = 0) -> str:
        self.nodes += 1
        need(self.nodes <= MAX_NODES and depth <= MAX_DEPTH, "legacy_value_complexity")
        self.spaces(vertical=depth > 0)
        ch = self.peek()
        need(bool(ch), "truncated_legacy_value")
        if ch == '"':
            self.string()
            return "string"
        if ch == "{" or ch == "[":
            self.eat(ch)
            close = "}" if ch == "{" else "]"
            seen: set[str] = set()
            self.spaces(vertical=True)
            while self.peek() != close:
                need(bool(self.peek()), "truncated_legacy_container")
                if ch == "{":
                    key = self.string()
                    need(key not in seen and len(key) <= MAX_TOKEN, "duplicate_or_unbounded_legacy_dict_key")
                    seen.add(key)
                    self.spaces(vertical=True)
                    self.eat(":")
                self.value(depth+1)
                self.spaces(vertical=True)
                if self.peek() == close:
                    break
                self.eat(",")
                self.spaces(vertical=True)
                need(self.peek() != close, "noncanonical_legacy_trailing_comma")
            self.eat(close)
            return "dictionary" if ch == "{" else "array"
        num = NUM.match(self.text, self.i)
        if num is not None:
            self.i = num.end()
            need(len(num.group()) <= 96, "legacy_numeric_token_too_large")
            return "number"
        for literal in ("true", "false", "null"):
            if self.text.startswith(literal, self.i):
                self.i += len(literal)
                return literal
        raise Refusal("unsupported_variant_or_truncated_value")

    def document(self) -> Legacy:
        section: str | None = None
        folded_sections: set[str] = set()
        entries: set[tuple[str, str]] = set()
        known: dict[str, tuple[str, str]] = {}
        opaque: list[tuple[str,str,str]] = []
        opaque_size = 0
        while self.i < len(self.text):
            line_start = self.i
            self.spaces()
            curr = self.peek()
            if curr in ("\r","\n",";"):
                self.eol()
                continue
            if curr == "[":
                self.eat("[")
                m = META_KEY.match(self.text, self.i)
                need(m is not None, "unsupported_legacy_section")
                section = m.group()
                self.i = m.end()
                self.eat("]")
                self.eol()
                folded = section.casefold()
                need(folded not in folded_sections, "duplicate_or_aliased_section")
                need(len(folded_sections) < MAX_SECTIONS, "legacy_section_count_bound")
                need(folded not in {"dialogue","relationships"} or section in {"dialogue","relationships"},
                     "reserved_section_alias")
                folded_sections.add(folded)
                continue
            need(section is not None, "legacy_assignment_outside_section")
            key = self.field_key()
            identity = section,key
            need(identity not in entries and len(entries) < MAX_RECORDS, "duplicate_or_unbounded_legacy_key")
            entries.add(identity)
            self.spaces()
            self.eat("=")
            self.spaces()
            begin = self.i
            kind = self.value()
            literal = self.text[begin:self.i]
            self.eol()
            if section == "relationships" and key in PEOPLE:
                need(kind == "number", "relationship_requires_float_token")
                known[key] = exact_float(literal)
            elif identity == ("dialogue", "memory"):
                need(kind == "dictionary", "incompatible_legacy_dialogue_shape")
                # WorldCheckpoint's audited stock dialogue remains authoritative.
            else:
                need(section != "relationships" or key.casefold() not in PEOPLE, "resident_key_alias")
                need(section != "dialogue" or key.casefold() != "memory", "dialogue_key_alias")
                raw = self.text[line_start:self.i].encode("utf-8")
                opaque_size += len(raw)
                need(opaque_size <= MAX_OPAQUE_BYTES, "legacy_opaque_bound")
                opaque.append((section,key,base64.b64encode(raw).decode("ascii")))
        need(set(known) == set(PEOPLE) and ("dialogue","memory") in entries, "legacy_document_incomplete")
        return Legacy(tuple((id,*known[id]) for id in PEOPLE), tuple(opaque), sha256(self.raw).hexdigest(), len(self.raw))


def parse_legacy(raw: bytes) -> Legacy:
    return Config(raw).document()


def canonical_record(section: str, key: str, encoded: str) -> bytes:
    """Validate an opaque archived assignment by identity, not by reserializing it."""
    need(type(section) is str and META_KEY.fullmatch(section) is not None and type(key) is str and 0 < len(key) <= MAX_TOKEN and all(ord(char) >= 32 for char in key),
         "invalid_opaque_legacy_identity")
    need(section.casefold() not in {"dialogue","relationships"} or section in {"dialogue","relationships"}, "reserved_section_alias")
    need(section != "relationships" or key.casefold() not in PEOPLE, "opaque_attempted_live_actor")
    need(section != "dialogue" or key.casefold() != "memory", "opaque_attempted_dialogue_restore")
    need(type(encoded) is str and len(encoded) <= (MAX_OPAQUE_BYTES * 4 // 3 + 8), "opaque_legacy_encoding_bound")
    try:
        raw=base64.b64decode(encoded,validate=True)
    except (ValueError, TypeError):
        raise Refusal("invalid_opaque_legacy_encoding") from None
    need(bool(raw) and base64.b64encode(raw).decode("ascii")==encoded,"noncanonical_opaque_legacy_encoding")
    parser=Config(raw)
    parser.spaces()
    actual=parser.field_key()
    need(actual==key,"opaque_legacy_identity_mismatch")
    parser.spaces();parser.eat("=");parser.value();parser.eol()
    need(parser.i==len(parser.text),"opaque_legacy_multi_assignment")
    return raw

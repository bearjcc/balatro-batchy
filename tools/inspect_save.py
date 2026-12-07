#!/usr/bin/env python3
"""Peek at Balatro save.jkr (deflate + Lua table text). Does not execute the payload."""
import sys
import zlib
from pathlib import Path

def main():
    if len(sys.argv) < 2:
        print("usage: inspect_save.py path/to/save.jkr", file=sys.stderr)
        sys.exit(2)
    raw = Path(sys.argv[1]).read_bytes()
    if raw.startswith(b"return"):
        text = raw.decode("utf-8", errors="replace")
    else:
        text = zlib.decompress(raw).decode("utf-8", errors="replace")
    print(text[:8000])
    if len(text) > 8000:
        print("\n... truncated ...")

if __name__ == "__main__":
    main()
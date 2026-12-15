#!/usr/bin/env python3
"""Read-only exact-source OROM delivery inspection; never assembles an output."""
from assemble_delivery import main

if __name__ == "__main__":
    raise SystemExit(main(inspect_only=True))

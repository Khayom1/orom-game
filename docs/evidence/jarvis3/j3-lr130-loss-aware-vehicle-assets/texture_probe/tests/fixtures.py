"""Original integer-only LR130 reference atlas and minimal positive/negative KTX2 fixtures."""
from __future__ import annotations

import struct
import zlib

SIZE = 128
KINDS = ("opaque", "alpha")
KTX2_ID = bytes.fromhex("ab4b5458203230bb0d0a1a0a")


def atlas(kind: str) -> bytes:
    """Unpremultiplied RGBA8, with four quadrant stress cases and no external inputs."""
    if kind not in KINDS:
        raise ValueError("unknown fixture kind")
    out = bytearray()
    for y in range(SIZE):
        for x in range(SIZE):
            u, v = x % 64, y % 64
            if y < 64 and x < 64:  # smooth automotive-coating-like gradient, not vehicle art
                rgb = (20 + 3 * u, 34 + 2 * v, 50 + ((2 * u + v) % 144))
                a = 4 * u + (v & 3)
            elif y < 64:  # high-frequency dark/light trim with displaced colored hairlines
                base = (26, 194, 58) if ((u // 3 + v // 4) & 1) else (211, 29, 120)
                rgb = (246, 230, 29) if (u - 2 * v) % 13 == 0 else base
                a = 255 if (u // 4 + v // 4) & 1 else 24
            elif x < 64:  # hard circular emblem edge; deliberately misaligned with 4x4 blocks
                d2 = (u - 31) ** 2 + (v - 29) ** 2
                rgb = (252, 215, 34) if 250 < d2 < 720 else (13, 63, 143)
                a = 0 if d2 > 730 else (255 if d2 < 645 else 128)
            else:  # dense grime-like deterministic stencil and ramps
                n = ((u * 37 ^ v * 109 ^ (u * v + 17) * 11) >> 1) & 63
                rgb = (36 + n + 2 * u, 41 + n + v, 27 + n + u + v)
                a = (13 * u + 7 * v) & 255
            out.extend((*rgb, 255 if kind == "opaque" else a))
    return bytes(out)


def png(rgba: bytes) -> bytes:
    stride = SIZE * 4
    if len(rgba) != stride * SIZE:
        raise ValueError("RGBA8 fixture dimensions mismatch")

    def chunk(name: bytes, body: bytes) -> bytes:
        payload = name + body
        return struct.pack(">I", len(body)) + payload + struct.pack(">I", zlib.crc32(payload))

    scan = b"".join(b"\x00" + rgba[o:o + stride] for o in range(0, len(rgba), stride))
    return (b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", SIZE, SIZE, 8, 6, 0, 0, 0))
            + chunk(b"IDAT", zlib.compress(scan, level=9)) + chunk(b"IEND", b""))


def ktx2(vk_format: int, block_w: int, block_h: int, model: int, transfer: int,
         plane_bytes: int, samples: list[tuple[int, int, int, int]], levels: list[bytes],
         layer_count: int = 0) -> bytes:
    """Author a small KTX2, un-supercompressed 2D, using Khronos basic DFD + level index."""
    block_size = 24 + 16 * len(samples)
    dfd = struct.pack("<IIHH4B4B8B", 4 + block_size, 0, 2, block_size, model, 1, transfer, 0,
                      block_w - 1, block_h - 1, 0, 0, plane_bytes, *([0] * 7))
    for bit_offset, bit_count, channel, upper in samples:
        dfd += struct.pack("<HBBIII", bit_offset, bit_count - 1, channel, 0, 0, upper)
    dfd_offset = 80 + 24 * len(levels)
    index = [b""] * len(levels)
    payload = b""
    offset = dfd_offset + len(dfd)
    # KTX2 stores the smallest mip first despite index order being largest first.
    align = max(4, plane_bytes)
    for i in reversed(range(len(levels))):
        data = levels[i]
        nd = max(1, SIZE >> i)
        expected = ((nd + block_w - 1) // block_w * ((nd + block_h - 1) // block_h)
                    * plane_bytes * max(1, layer_count))
        if len(data) != expected:
            raise ValueError(f"KTX2 mip {i} length {len(data)} != {expected}")
        pad = (-offset) % align
        offset += pad
        index[i] = struct.pack("<QQQ", offset, len(data), len(data))
        payload += b"\x00" * pad + data
        offset += len(data)
    return (KTX2_ID + struct.pack("<13I2Q", vk_format, 1, SIZE, SIZE, 0, layer_count, 1,
                                 len(levels), 0, dfd_offset, len(dfd), 0, 0, 0, 0)
            + b"".join(index) + dfd + payload)


def ktx_raw_uint(rgba: bytes, *, layers: int = 0) -> bytes:
    # UINT is deliberately chosen because pinned Godot maps this exact Vulkan format to RGBA8.
    return ktx2(41, 1, 1, 1, 1, 4, [(8 * i, 8, c, 1) for i, c in enumerate((0, 1, 2, 15))],
                [rgba * max(1, layers)], layers)


def ktx_etc2_rgba8(levels: list[bytes]) -> bytes:
    return ktx2(151, 4, 4, 161, 1, 16, [(0, 64, 15, 0xffffffff), (64, 64, 2, 0xffffffff)], levels)


def ktx_astc_ldr(levels: list[bytes]) -> bytes:
    # Pinned loader maps ASTC SRGB (not UNORM) to Godot's LDR ASTC enum.
    return ktx2(158, 4, 4, 162, 2, 16, [(0, 128, 0, 0xffffffff)], levels)

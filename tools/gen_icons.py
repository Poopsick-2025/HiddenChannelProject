import math
import os
import struct
import zlib

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "Image", "icons")
SIZE = 32


def png(path, pixels):
    raw = b"".join(
        b"\x00" + b"".join(bytes(p) for p in row) for row in pixels
    )

    def chunk(tag, data):
        return (
            struct.pack(">I", len(data))
            + tag
            + data
            + struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF)
        )

    ihdr = struct.pack(">IIBBBBB", SIZE, SIZE, 8, 6, 0, 0, 0)
    with open(path, "wb") as f:
        f.write(b"\x89PNG\r\n\x1a\n")
        f.write(chunk(b"IHDR", ihdr))
        f.write(chunk(b"IDAT", zlib.compress(raw, 9)))
        f.write(chunk(b"IEND", b""))


def canvas():
    return [[(0, 0, 0, 0) for _ in range(SIZE)] for _ in range(SIZE)]


def put(px, x, y, color):
    if 0 <= x < SIZE and 0 <= y < SIZE:
        px[y][x] = color


def triangle(px, a, b, c, color):
    def sign(p1, p2, p3):
        return (p1[0] - p3[0]) * (p2[1] - p3[1]) - (p2[0] - p3[0]) * (p1[1] - p3[1])

    for y in range(SIZE):
        for x in range(SIZE):
            p = (x + 0.5, y + 0.5)
            d1 = sign(p, a, b)
            d2 = sign(p, b, c)
            d3 = sign(p, c, a)
            neg = d1 < 0 or d2 < 0 or d3 < 0
            pos = d1 > 0 or d2 > 0 or d3 > 0
            if not (neg and pos):
                put(px, x, y, color)


def ring(px, cx, cy, radius, thickness, color):
    for y in range(SIZE):
        for x in range(SIZE):
            d = math.hypot(x + 0.5 - cx, y + 0.5 - cy)
            if radius - thickness <= d <= radius:
                put(px, x, y, color)


def bar(px, x0, y0, x1, y1, color):
    for y in range(y0, y1 + 1):
        for x in range(x0, x1 + 1):
            put(px, x, y, color)


def disc(px, cx, cy, radius, color):
    for y in range(SIZE):
        for x in range(SIZE):
            if math.hypot(x + 0.5 - cx, y + 0.5 - cy) <= radius:
                put(px, x, y, color)


W = (255, 255, 255, 230)


def main():
    os.makedirs(OUT, exist_ok=True)

    send = canvas()
    triangle(send, (7, 5), (26, 16), (7, 27), W)
    png(os.path.join(OUT, "send.png"), send)

    attach = canvas()
    ring(attach, 16, 16, 12, 2.5, W)
    bar(attach, 10, 15, 21, 17, W)
    bar(attach, 15, 10, 17, 21, W)
    png(os.path.join(OUT, "attach.png"), attach)

    settings = canvas()
    bar(settings, 6, 9, 25, 10, W)
    bar(settings, 6, 15, 25, 16, W)
    bar(settings, 6, 21, 25, 22, W)
    disc(settings, 11, 10, 3, (25, 26, 29, 255))
    disc(settings, 21, 16, 3, (25, 26, 29, 255))
    disc(settings, 14, 22, 3, (25, 26, 29, 255))
    ring(settings, 11, 10, 4, 1.5, W)
    ring(settings, 21, 16, 4, 1.5, W)
    ring(settings, 14, 22, 4, 1.5, W)
    png(os.path.join(OUT, "settings.png"), settings)

    print("WROTE", OUT)


if __name__ == "__main__":
    main()
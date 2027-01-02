#! /usr/bin/env python3
"""Read the QR codes in the output of a terminal, as a phone would do, and print their contents. It requires zbarimg."""

import re
import subprocess
import sys

with open(sys.argv[1], encoding="utf-8", errors="replace") as file:
    text = re.sub(r"\x1b(\[[0-9;?]*[A-Za-z]|[()][A-Z0-9])", "", file.read()).replace("\r", "")

codes = []
code = []
for line in text.split("\n") + [""]:
    row = line.strip(" ")
    if len(row) > 20 and not row.strip("█▀▄ "):
        code.append(row)
    else:
        # The first row is the white margin
        if len(code) > 10 and not code[0].strip("█"):
            codes.append(code)
        code = []

for code in codes:
    width = len(code[0])
    pixels = []
    for row in code:
        assert len(row) == width, "a row has a different width"
        for light in "█▀", "█▄":
            pixels.append("".join("0" if character in light else "1" for character in row))

    # Each module of the code has to be bigger than a pixel
    scale = 6
    image = [" ".join(pixel for pixel in row for _ in range(scale)) for row in pixels for _ in range(scale)]
    data = f"P1\n{width * scale} {len(image)}\n" + "\n".join(image) + "\n"
    with open("/tmp/qr.pbm", "w", encoding="ascii") as file:
        file.write(data)
    result = subprocess.run(["zbarimg", "--quiet", "--raw", "/tmp/qr.pbm"], capture_output=True, text=True, check=False)
    print(result.stdout.strip() or "UNREADABLE")

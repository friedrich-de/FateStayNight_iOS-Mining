"""Counts dents in recordings of the game's sound: a loud value followed at once by one a fifth
to a quarter lower that does not go on falling. KiriKit's old limiter made them at every loud
peak, heard as a rattle in the voices (docs/DEVELOPING.md, "The sound output").

    python3 tools/sound/dents.py FILE...

A file is a WAV of 16-bit integers or 32-bit floats, or, named *.f32, raw 32-bit float stereo at
48 kHz as SHIORIKRKR_AUDIO_DUMP writes it. The recording may have any volume, but it has to be the
output value for value: a lossy format or a change of sample rate blurs the dents. A steep wave
now and then passes for one, so a sound recording has a handful a minute, not hundreds.
"""
import array
import struct
import sys


def read(name):
    """The values (all channels in turn), the value of full scale, the channels, the rate."""
    with open(name, "rb") as file:
        data = file.read()
    kind, channels, rate = 3, 2, 48000
    if not name.endswith(".f32"):
        if data[:4] != b"RIFF" or data[8:12] != b"WAVE":
            raise SystemExit("%s: not a WAV file" % name)
        at, body = 12, None
        while body is None:
            if at + 8 > len(data):
                raise SystemExit("%s: no sound in it" % name)
            tag, size = data[at:at + 4], struct.unpack("<I", data[at + 4:at + 8])[0]
            if tag == b"fmt ":
                kind, channels, rate = struct.unpack("<HHI", data[at + 8:at + 16])
                bits = struct.unpack("<H", data[at + 22:at + 24])[0]
                if kind == 0xFFFE:  # the real kind stands further on
                    kind = struct.unpack("<H", data[at + 32:at + 34])[0]
                if (kind, bits) not in ((1, 16), (3, 32)):
                    raise SystemExit("%s: neither 16-bit integers nor 32-bit floats" % name)
            if tag == b"data":
                # A recorder that was stopped leaves a size of 0 or a far too large one.
                body = data[at + 8:at + 8 + size] if 0 < size < len(data) else data[at + 8:]
            at += 8 + size + size % 2
        data = body
    values = array.array("f" if kind == 3 else "h")
    values.frombytes(data[:len(data) // values.itemsize * values.itemsize])
    return values, 1.0 if kind == 3 else 32768.0, channels, rate


def main(names):
    for name in names:
        values, full, channels, rate = read(name)
        seconds = len(values) / channels / rate
        top = max(max(values), -min(values)) if values else 0
        if not top:
            print("%s: %.1f s, silent" % (name, seconds))
            continue
        loud = dents = 0
        for channel in range(channels):
            line = values[channel::channels]
            for one, two, three in zip(line, line[1:], line[2:]):
                if one < 0:
                    one, two, three = -one, -two, -three
                if one > 0.93 * top:
                    loud += 1
                    if 0.75 * top < two < 0.82 * top and three > two - 0.02 * top:
                        dents += 1
        print("%s: %.1f s at %d Hz, highest value %.4f of full scale, %d loud values, %d dents"
              % (name, seconds, rate, top / full, loud, dents))


if __name__ == "__main__":
    if len(sys.argv) < 2:
        raise SystemExit(__doc__)
    main(sys.argv[1:])

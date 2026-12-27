"""TCP integration with the actual SimuCNC form; no physical equipment."""
import os
import socket
import subprocess
import sys
import time
from contextlib import contextmanager
from pathlib import Path

EXE = Path(os.environ.get("SIMUCNC_TEST_SERVER", str(Path(__file__).resolve().parents[1] / "src/simucnc/SimuCNC.exe")))
STARTUP = None
if os.name == "nt":
    STARTUP = subprocess.STARTUPINFO()
    STARTUP.dwFlags |= subprocess.STARTF_USESHOWWINDOW
    STARTUP.wShowWindow = 0


@contextmanager
def server(*switches):
    try:
        with socket.create_connection(("127.0.0.1", 9000), timeout=.2):
            raise RuntimeError("Port 9000 already in use; refusing to test another server")
    except (ConnectionRefusedError, TimeoutError):
        pass
    p = subprocess.Popen([str(EXE), "-tcp", *switches], startupinfo=STARTUP)
    try:
        yield p
    finally:
        p.terminate()
        p.wait(timeout=5)


@contextmanager
def connection(p):
    for _ in range(30):
        try:
            s = socket.create_connection(("127.0.0.1", 9000), timeout=1)
            break
        except OSError:
            assert p.poll() is None, "SimuCNC exited"
            time.sleep(.1)
    else:
        raise AssertionError("TCP listener failed")
    with s:
        s.settimeout(8)
        with s.makefile("rb") as inp:
            yield s, inp


def line(inp):
    data = inp.readline()
    assert data, "unexpected disconnect"
    return data.strip()


def expect(inp, expected):
    data = line(inp)
    assert expected in data, (expected, data)
    return data


def grbl():
    with server("-grbl") as p:
        with connection(p) as (s, inp):
            expect(inp, b"Grbl 1.1h")
            s.sendall(b"$")
            time.sleep(.1)
            s.sendall(b"I\r\n")
            expect(inp, b"[VER:")
            assert line(inp) == b"ok"
            s.sendall(b"G90\nG1 X10 Y20 F6000\n; preparacao\nM3 S100\nG1 X11 F6000\nM5\n")
            for _ in range(6):
                assert line(inp) == b"ok"
            s.sendall(b"?")
            expect(inp, b"<Idle|MPos:11.000,20.000")
            s.sendall(b"$J=G91 Z5.000 F600\n")
            assert line(inp) == b"ok"
            s.sendall(b"?")
            expect(inp, b"11.000,20.000,5.000")
            s.sendall(b"G2 X2 I1\n")
            assert line(inp) == b"error:20"
            s.sendall(b"G1 X9999 F6000\n")
            assert line(inp) == b"error:15"
            s.sendall(b"?")
            expect(inp, b"<Idle|")
            s.sendall(b"G1 X30 F60\n")
            time.sleep(.2)
            s.sendall(b"!?")
            expect(inp, b"<Hold:0|")
            s.sendall(b"~?")
            expect(inp, b"<Run|")
            s.sendall(b"G1 X40\nG1 X")
            s.sendall(b"\x18")
            expect(inp, b"Grbl 1.1h")
            s.sendall(b"G90\n")
            assert line(inp) == b"ok"
            s.sendall(b"?")
            expect(inp, b"<Idle|MPos:0.000,0.000,0.000")
        time.sleep(.3)
        with connection(p) as (s, inp):
            expect(inp, b"Grbl 1.1h")
            s.sendall(b"?")
            expect(inp, b"<Idle|MPos:0.000,0.000,0.000")
    print("PASS: GRBL TCP fragmented $I, CRLF, ordered comments/M5, jog, errors, hold/resume, reset, reconnect")


def marlin(client, args):
    with server() as p:
        with connection(p) as (s, inp):
            assert line(inp) == b"start"
            s.sendall(b"M11")
            time.sleep(.1)
            s.sendall(b"5\r\n")
            expect(inp, b"FIRMWARE_NAME:Marlin")
            assert line(inp) == b"ok"
            s.sendall(b"G90\nG1 X10 Y20 F6000\n; comentario\n")
            for _ in range(3):
                assert line(inp) == b"ok"
            s.sendall(b"M114\n")
            response = expect(inp, b"X:10")
            assert b"Y:20" in response
            assert line(inp) == b"ok"
            s.sendall(b"G91\nG1 Z5 F600\nG90\n")
            for _ in range(3):
                assert line(inp) == b"ok"
            s.sendall(b"M114\n")
            response = expect(inp, b"Z:5")
            assert b"X:10" in response and b"Y:20" in response
            assert line(inp) == b"ok"
            s.sendall(b"M105\n")
            expect(inp, b"ok T:")
        time.sleep(.3)
        with connection(p) as (s, inp):
            assert line(inp) == b"start"
            s.sendall(b"M114\n")
            expect(inp, b"X:0")
            assert line(inp) == b"ok"
        time.sleep(.3)
        assert client.exists(), "Compile tests/test_multicnc_tcp.lpr first"
        subprocess.run([str(client), *args], check=True, timeout=200)
    print("PASS: Marlin startup, fragmented command, CRLF, batch, movement, temperature, reconnect and full print")


if __name__ == "__main__":
    grbl()
    client = Path(sys.argv[1]) if len(sys.argv) > 1 else Path(__file__).resolve().parent / "lib/test_multicnc_tcp.exe"
    marlin(client, sys.argv[2:])

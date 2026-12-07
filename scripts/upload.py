#!/usr/bin/env python3
"""Upload a raw image to the UART bootloader (requires pyserial)."""
import argparse, struct, time
from pathlib import Path

def frame(payload):
    if not 2<=len(payload)<=8*1024*1024:
        raise ValueError('Image must contain 2 bytes to 8 MiB')
    return struct.pack('<I',len(payload))+payload+struct.pack('<I',sum(payload)&0xffffffff)

def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument('port',help='Serial port, e.g. /dev/ttyUSB0')
    p.add_argument('image',type=Path,help='Raw binary linked at 0x80000000')
    p.add_argument('--baud',type=int,default=115200)
    p.add_argument('--timeout',type=float,default=30,help='Seconds to wait for reset prompt')
    a=p.parse_args();payload=a.image.read_bytes();packet=frame(payload)
    import serial
    with serial.Serial(a.port,a.baud,timeout=0.1,write_timeout=60) as port:
        print('Waiting for >; reset the chip if it has already started a program.',flush=True)
        deadline=time.monotonic()+a.timeout
        while port.read(1)!=b'>':
            if time.monotonic()>deadline:raise SystemExit('No boot prompt received')
        for offset in range(0,len(packet),256):
            port.write(packet[offset:offset+256]);port.flush()
        deadline=time.monotonic()+10
        while time.monotonic()<deadline:
            answer=port.read(1)
            if answer==b'K':print(f'Running {len(payload)} bytes at 0x80000000');return
            if answer in [b'E',b'M']:raise SystemExit(f'Bootloader rejected image: {answer.decode()}')
        raise SystemExit('No acknowledgement; reset and retry')
if __name__=='__main__':main()

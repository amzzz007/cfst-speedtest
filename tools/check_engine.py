#!/usr/bin/env python3
"""CI 用：校验测速引擎是 aarch64 ELF 可执行文件。"""
import struct
import sys


def main() -> int:
    path = sys.argv[1] if len(sys.argv) > 1 else 'assets/engine/cfst-arm64'
    with open(path, 'rb') as f:
        head = f.read(64)
    if head[:4] != b'\x7fELF':
        print(f'::error::{path} 不是 ELF 文件')
        return 1
    if head[4] != 2:
        print(f'::error::{path} 不是 64 位 ELF')
        return 1
    machine = struct.unpack_from('<H', head, 18)[0]
    if machine != 183:
        print(f'::error::{path} 架构不是 aarch64（machine={machine}）')
        return 1
    e_type = struct.unpack_from('<H', head, 16)[0]
    kind = {2: 'EXEC', 3: 'DYN/PIE'}.get(e_type, str(e_type))
    import os
    size = os.path.getsize(path)
    print(f'引擎校验通过：aarch64 ELF（{kind}，{size} 字节）')
    return 0


if __name__ == '__main__':
    sys.exit(main())

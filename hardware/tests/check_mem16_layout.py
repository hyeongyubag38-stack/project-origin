"""Fixed 16 x 64 byte candidate: exhaustively verify mapping bijection."""
def locate(addr, xor):
    offset = addr & 63
    mask = ((addr & 1) << 3) | ((addr & 2) << 1) | ((addr & 4) >> 2)
    return ((addr >> 6) ^ (mask if xor else 0), offset)

for xor in (False, True):
    locations = {locate(addr, xor) for addr in range(1024)}
    if locations != {(bank, offset) for bank in range(16) for offset in range(64)}:
        raise RuntimeError(f"invalid geometry XOR={int(xor)}")
    if xor and len({locate(addr, xor)[0] for addr in range(8)}) != 8:
        raise RuntimeError("XOR does not spread a contiguous eight-byte group")
    print(f"MEM16 LAYOUT PASS XOR={int(xor)} addresses={len(locations)}")

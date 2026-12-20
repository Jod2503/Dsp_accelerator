"""Independent integer reference and arithmetic work estimator."""
from dataclasses import dataclass, field
GENERAL, SYMMETRIC, BYPASS = 0, 1, 2
MIN, MAX = -32768, 32767

def quantize(a):
    """Q2.30 accumulator -> Q1.15: nearest, ties away from zero, saturate."""
    r = (abs(a) + 16384) // 32768
    if a < 0:
        r = -r
    return max(MIN, min(MAX, r)), int(not MIN <= r <= MAX)

@dataclass
class DSP:
    coefficients: list = field(default_factory=lambda: [0]*32)
    history: list = field(default_factory=lambda: [0]*32)
    taps: int = 1
    mode: int = BYPASS
    decimation: int = 1
    index: int = 0

    def clear(self):
        self.history = [0]*32
        self.index = 0

    def configure(self, taps, mode, decimation):
        if not (1 <= taps <= 32 and mode in (GENERAL,SYMMETRIC,BYPASS) and 1 <= decimation <= 16):
            return 1
        self.taps, self.mode, self.decimation = taps, mode, decimation
        self.clear()
        return 0

    def write(self, addr, value):
        assert 0 <= addr < 32 and MIN <= value <= MAX
        self.coefficients[addr] = value

    def sample(self, x):
        assert MIN <= x <= MAX
        idx = self.index
        self.index += 1
        self.history = [x] + self.history[:-1]
        if idx % self.decimation:
            return None
        if self.mode == BYPASS:
            return x, 0, idx & 0xffffffff
        c = self.coefficients
        n = self.taps
        h = self.history
        # Independent reference: compute every term in a direct convolution.
        acc = sum(h[i] * c[min(i,n-1-i) if self.mode == SYMMETRIC else i] for i in range(n))
        # Check the alternative arithmetic identity before spilling to 16 bits.
        if self.mode == SYMMETRIC:
            paired = sum((h[i]+(h[n-1-i] if i!=n-1-i else 0))*c[i] for i in range((n+1)//2))
            assert acc == paired
        y,sat = quantize(acc)
        return y,sat,idx & 0xffffffff

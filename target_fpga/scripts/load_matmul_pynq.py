#!/usr/bin/env python3
"""
PYNQ Overlay Driver for npu_axilite
Run on PYNQ-Z2 or ZedBoard with PYNQ v3.0+ image.
"""

import numpy as np
from pynq import Overlay, allocate
import argparse

# Register Map (same as bare-metal driver)
REG_CTRL      = 0x00
REG_STATUS    = 0x04
REG_WEIGHT_BASE = 0x20
REG_IN_A_BASE   = 0x08
REG_PSUM_BASE   = 0x80

class PynqTinyGPU:
    def __init__(self, bitstream_path, ip_name="npu_axilite_0"):
        self.overlay = Overlay(bitstream_path)
        self.ip = getattr(self.overlay, ip_name)
        self.axi = self.ip.mmio  # Memory-mapped I/O access
    
    def write_reg(self, offset, value):
        self.axi.write(offset, value & 0xFFFFFFFF)
    
    def read_reg(self, offset):
        return self.axi.read(offset)
    
    def load_weights(self, W):
        """Load 4x4 weight matrix (row-major, INT8)"""
        W_flat = W.flatten()
        for i, val in enumerate(W_flat):
            self.write_reg(REG_WEIGHT_BASE + i * 4, int(val) & 0xFF)
    
    def load_activations(self, A):
        """Load 4-element activation vector (INT8)"""
        for i, val in enumerate(A):
            self.write_reg(REG_IN_A_BASE + i * 4, int(val) & 0xFF)
    
    def start(self):
        self.write_reg(REG_CTRL, 1)
    
    def wait_done(self, timeout_ms=1000):
        import time
        start = time.time()
        while (time.time() - start) * 1000 < timeout_ms:
            if self.read_reg(REG_STATUS) & 0x2:
                return True
            time.sleep(0.001)
        return False
    
    def read_psums(self):
        psums = np.zeros((4, 4), dtype=np.int32)
        for i in range(4):
            for j in range(4):
                flat = i * 4 + j
                val = self.read_reg(REG_PSUM_BASE + flat * 4)
                if val >= 0x80000000:
                    val -= 0x100000000
                psums[i, j] = val
        return psums
    
    def run_matmul(self, A, B):
        """Execute 4x4 matrix multiply: C = A @ B"""
        self.load_weights(B)
        results = np.zeros((4, 4), dtype=np.int32)
        
        for row in range(4):
            self.load_activations(A[row, :])
            self.start()
            if not self.wait_done():
                raise TimeoutError("Accelerator timeout")
            psums = self.read_psums()
            results[row, :] = psums[3, :]
        
        return results


def main():
    parser = argparse.ArgumentParser(description='PYNQ npu MatMul Test')
    parser.add_argument('bitstream', help='Path to .bit file')
    parser.add_argument('--ip-name', default='npu_axilite_0', help='IP instance name in overlay')
    parser.add_argument('--seed', type=int, default=42, help='Random seed')
    args = parser.parse_args()
    
    np.random.seed(args.seed)
    
    A = np.random.randint(-128, 127, size=(4, 4), dtype=np.int8)
    B = np.random.randint(-128, 127, size=(4, 4), dtype=np.int8)
    golden = np.matmul(A.astype(np.int32), B.astype(np.int32))
    
    print("Matrix A:\n", A)
    print("\nMatrix B:\n", B)
    print("\nGolden Result:\n", golden)
    
    try:
        accel = PynqTinyGPU(args.bitstream, args.ip_name)
        print("\nRunning on hardware...")
        hw_result = accel.run_matmul(A, B)
        
        print("\nHardware Result:\n", hw_result)
        
        if np.array_equal(golden, hw_result):
            print("\n==================")
            print("       PASS       ")
            print("==================")
            return 0
        else:
            print("\n==================")
            print("       FAIL       ")
            print("==================")
            print("Diff:\n", golden - hw_result)
            return 1
            
    except Exception as e:
        print(f"\nERROR: {e}")
        return 1


if __name__ == "__main__":
    import sys
    sys.exit(main())

#!/usr/bin/env python3
"""
Zynq-7000 (xc7z020clg484-1) Host Driver for npu_axilite
Uses /dev/mem mmap for bare-metal or Linux userspace access.
For PYNQ, use pynq.overlay.Overlay instead.
"""

import mmap
import struct
import numpy as np
import sys
import time
import argparse

# Zynq-7000 Address Map (from PS configuration)
# S_AXI_GP0 base address: 0x4000_0000 (default for Zynq-7000)
# Our accelerator mapped at offset 0x0000_0000 within GP0
AXI_GP0_BASE = 0x4000_0000
ACCEL_BASE = AXI_GP0_BASE + 0x0000_0000  # Offset within GP0
ACCEL_SIZE = 0x1000  # 4 KB address space

# Register Map (matches npu_top Wishbone map via AXI-Lite bridge)
REG_CTRL      = 0x00  # R/W: bit0=start, bit1=clear_done
REG_STATUS    = 0x04  # R:   bit0=busy, bit1=done
REG_WARP_SET  = 0xC0  # R/W: warp active set
REG_WARP_SYNC = 0xC4  # R/W: warp sync request

# Weight/Activation/PSUM registers (16 each, 4 bytes each)
REG_WEIGHT_BASE = 0x20  # 0x20-0x5C: 16 weights
REG_IN_A_BASE   = 0x08  # 0x08-0x14: 4 activations (broadcast to rows)
REG_PSUM_BASE   = 0x80  # 0x80-0xBC: 16 psums (row-major)

class ZynqAccelDriver:
    def __init__(self, base_addr=ACCEL_BASE, size=ACCEL_SIZE):
        self.base_addr = base_addr
        self.size = size
        self.mem_fd = None
        self.mem = None
        self._open()
    
    def _open(self):
        try:
            self.mem_fd = open('/dev/mem', 'r+b')
            self.mem = mmap.mmap(self.mem_fd.fileno(), self.size, offset=self.base_addr)
        except PermissionError:
            print("ERROR: Need root privileges for /dev/mem access")
            print("Run with sudo or add user to 'kmem' group")
            sys.exit(1)
        except FileNotFoundError:
            print("ERROR: /dev/mem not found. Enable CONFIG_DEVMEM in kernel.")
            sys.exit(1)
    
    def close(self):
        if self.mem:
            self.mem.close()
        if self.mem_fd:
            self.mem_fd.close()
    
    def __enter__(self):
        return self
    
    def __exit__(self, *args):
        self.close()
    
    def write_reg(self, offset, value):
        """Write 32-bit register"""
        self.mem[offset:offset+4] = struct.pack('<I', value & 0xFFFFFFFF)
    
    def read_reg(self, offset):
        """Read 32-bit register"""
        return struct.unpack('<I', self.mem[offset:offset+4])[0]
    
    def load_weights(self, W):
        """Load 4x4 weight matrix (row-major, INT8)"""
        W_flat = W.flatten()
        for i, val in enumerate(W_flat):
            self.write_reg(REG_WEIGHT_BASE + i * 4, int(val) & 0xFF)
    
    def load_activations(self, A):
        """Load 4-element activation vector (INT8), broadcast to 4 rows"""
        for i, val in enumerate(A):
            self.write_reg(REG_IN_A_BASE + i * 4, int(val) & 0xFF)
    
    def start(self):
        """Start accelerator"""
        self.write_reg(REG_CTRL, 1)
    
    def wait_done(self, timeout_ms=1000):
        """Poll for done bit"""
        start = time.time()
        while (time.time() - start) * 1000 < timeout_ms:
            status = self.read_reg(REG_STATUS)
            if status & 0x2:  # done bit
                return True
            time.sleep(0.001)
        return False
    
    def read_psums(self):
        """Read 4x4 psum matrix (row-major, INT32)"""
        psums = np.zeros((4, 4), dtype=np.int32)
        for i in range(4):
            for j in range(4):
                flat = i * 4 + j
                val = self.read_reg(REG_PSUM_BASE + flat * 4)
                # Sign extend from 32-bit
                if val >= 0x80000000:
                    val -= 0x100000000
                psums[i, j] = val
        return psums
    
    def run_matmul(self, A, B):
        """Execute 4x4 matrix multiply: C = A @ B (A=4x4, B=4x4)"""
        # Weight-stationary: B is weights, A is activations streamed per row
        # But our HW expects: weights loaded once, then activations per row
        # For full matmul, we need to run 4 times (one per row of A)
        # This is a simplified version - real use would stream rows
        
        self.load_weights(B)
        results = np.zeros((4, 4), dtype=np.int32)
        
        for row in range(4):
            self.load_activations(A[row, :])
            self.start()
            if not self.wait_done():
                raise TimeoutError("Accelerator timeout")
            psums = self.read_psums()
            results[row, :] = psums[3, :]  # Bottom row = full dot product
        
        return results


def main():
    parser = argparse.ArgumentParser(description='Zynq npu MatMul Test')
    parser.add_argument('--base', type=lambda x: int(x, 0), default=ACCEL_BASE,
                        help='Accelerator base address (default: 0x40000000)')
    parser.add_argument('--seed', type=int, default=42, help='Random seed')
    args = parser.parse_args()
    
    np.random.seed(args.seed)
    
    # Generate test matrices
    A = np.random.randint(-128, 127, size=(4, 4), dtype=np.int8)
    B = np.random.randint(-128, 127, size=(4, 4), dtype=np.int8)
    
    golden = np.matmul(A.astype(np.int32), B.astype(np.int32))
    
    print("Matrix A:")
    print(A)
    print("\nMatrix B:")
    print(B)
    print("\nGolden Result (A @ B):")
    print(golden)
    
    try:
        with ZynqAccelDriver(base_addr=args.base) as drv:
            print("\nRunning on hardware...")
            hw_result = drv.run_matmul(A, B)
            
            print("\nHardware Result:")
            print(hw_result)
            
            if np.array_equal(golden, hw_result):
                print("\n==================")
                print("       PASS       ")
                print("==================")
                return 0
            else:
                print("\n==================")
                print("       FAIL       ")
                print("==================")
                print("Diff:")
                print(golden - hw_result)
                return 1
                
    except Exception as e:
        print(f"\nERROR: {e}")
        return 1


if __name__ == "__main__":
    sys.exit(main())

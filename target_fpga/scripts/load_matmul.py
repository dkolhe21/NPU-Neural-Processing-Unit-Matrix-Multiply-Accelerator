#!/usr/bin/env python3
import serial
import numpy as np
import struct
import sys

def main():
    A = np.random.randint(-128, 127, size=(4, 4), dtype=np.int8)
    B = np.random.randint(-128, 127, size=(4, 4), dtype=np.int8)
    
    golden = np.matmul(A.astype(np.int32), B.astype(np.int32))
    
    print("Matrix A:\n", A)
    print("Matrix B:\n", B)
    print("Golden Result:\n", golden)
    
    try:
        ser = serial.Serial('/dev/ttyUSB0', 1000000, timeout=2.0)
    except Exception as e:
        print(f"FAIL: Serial error: {e}")
        sys.exit(1)
        
    ser.write(A.tobytes())
    ser.write(B.tobytes())
    
    raw_data = ser.read(64)
    if len(raw_data) < 64:
        print(f"FAIL: Timeout. Received {len(raw_data)}/64 bytes.")
        sys.exit(1)
        
    hw_result = np.array(struct.unpack('<16i', raw_data)).reshape(4, 4)
    print("Hardware Result:\n", hw_result)
    
    if np.array_equal(golden, hw_result):
        print("==================\n       PASS       \n==================")
    else:
        print("==================\n       FAIL       \n==================")

if __name__ == "__main__":
    main()

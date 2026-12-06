#include <stdint.h>
#include <stdio.h>

#define DIM 4

static int8_t A[DIM][DIM];
static int8_t B[DIM][DIM];
static int32_t C_ref[DIM][DIM];

void matmul_ref_init(const int8_t* a_flat, const int8_t* b_flat) {
    for (int i = 0; i < DIM*DIM; i++) {
        ((int8_t*)A)[i] = a_flat[i];
        ((int8_t*)B)[i] = b_flat[i];
    }
}

void matmul_ref_compute(void) {
    for (int i = 0; i < DIM; i++)
        for (int j = 0; j < DIM; j++) {
            int32_t acc = 0;
            for (int k = 0; k < DIM; k++)
                acc += (int32_t)A[i][k] * (int32_t)B[k][j];
            C_ref[i][j] = acc;
        }
}

void matmul_ref_read(int32_t* out) {
    for (int i = 0; i < DIM*DIM; i++) out[i] = ((int32_t*)C_ref)[i];
}

// Systolic weight-stationary golden model (matches hardware pipeline)
void systolic_ref_init(const int8_t* weights, const int8_t* acts) {
    // weights: 16 elements row-major [row][col]
    // acts: 4 elements [row]
    for (int i = 0; i < DIM; i++)
        for (int j = 0; j < DIM; j++)
            C_ref[i][j] = 0;
}

void systolic_ref_compute(const int8_t* weights, const int8_t* acts) {
    // Weight-stationary systolic: psum_out[i][j] = sum(A[k]*W[k][j] for k=0..i)
    for (int i = 0; i < DIM; i++) {
        for (int j = 0; j < DIM; j++) {
            int32_t acc = 0;
            for (int k = 0; k <= i; k++) {
                acc += (int32_t)acts[k] * (int32_t)weights[k * DIM + j];
            }
            C_ref[i][j] = acc;
        }
    }
}

void systolic_ref_read(int32_t* out) {
    for (int i = 0; i < DIM*DIM; i++) out[i] = ((int32_t*)C_ref)[i];
}
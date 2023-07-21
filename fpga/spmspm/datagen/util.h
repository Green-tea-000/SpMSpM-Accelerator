#ifndef __UTIL__
#define __UTIL__

#define FP_PRECISION 6

#include <cassert>
#include <iostream>
#include <fstream>
#include <sstream>
#include <string>
#include <vector>
#include <bitset>
#include <cmath>
#include <iomanip>
#include <algorithm>
#include <random>

#include "sparse_matrix.h"

namespace spm {

    std::string FixedPointToBinaryString(double fixed_point_number,
                                         int n_total_bits,
                                         int n_fractional_bits);
    std::string BinaryStringToVerilogHex(std::string binary_string,
                                         bool with_bit_width,
                                         bool zero_padding);
    void HexStringToUInt8Vector(std::string hex_string, std::vector<uint8_t>& result);

    std::string PointerToVerilogHex(int pointer, int bit_width);
    std::string ValueIndexToVerilogHex(ValueIndex value_index,
                                       int value_bit_width,
                                       int index_bit_width);

    std::string GetSparseMatrixFormatName(SparseMatrixFormat format);
    void PrintSparseMatrix(SparseMatrix& matrix);
    void PrintValueIndexArray(SparseMatrix& matrix);
    void PrintSparseMatrixToCSV(SparseMatrix& matrix, std::string filepath);
    void PrintSparseMatrixToCSVFormatCOO(SparseMatrix& matrix, std::string filepath);
    void GenerateSparseMatrix(int n_rows, int n_cols, double density,
                              int value_max, SparseMatrixFormat format,
                              int rand_seed,
                              SparseMatrix& matrix);
    void SplitSparseMatrix(SparseMatrix& matrix_in, int n_memory_channels,
                           std::vector<SparseMatrix>& matrix_out);

    void SparseMatrixInit(SparseMatrix& matrix, int n_rows, int n_cols, SparseMatrixFormat format);
    void SparseVectorScale(std::vector<ValueIndex>& v, int f, std::vector<ValueIndex>& v_scaled);
    void SparseVectorAdd(std::vector<ValueIndex>& vector_a,
                         std::vector<ValueIndex>& vector_b,
                         std::vector<ValueIndex>& vector_sum);
    void ZeroElimination(SparseMatrix& matrix);
    void PointerArrayCalc(SparseMatrix& matrix);
    void SparseMatrixAdd(SparseMatrix& matrix_a,
                         SparseMatrix& matrix_b,
                         SparseMatrix& matrix_sum);
    void SparseMatrixMul(SparseMatrix& matrix_a,
                         SparseMatrix& matrix_b,
                         int n_ways,
                         std::vector<SparseMatrix>& matrix_partial,
                         SparseMatrix& matrix_product);

} // namespace spm

#endif

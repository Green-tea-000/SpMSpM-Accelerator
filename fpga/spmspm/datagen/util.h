#ifndef __UTIL__
#define __UTIL__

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
    void GenerateSparseMatrix(int n_rows, int n_cols, double density,
                              int value_max, SparseMatrixFormat format,
                              int rand_seed,
                              SparseMatrix& matrix);
    void SplitSparseMatrix(SparseMatrix& matrix_in, int n_memory_channels,
                           std::vector<SparseMatrix>& matrix_out);

} // namespace spm

#endif

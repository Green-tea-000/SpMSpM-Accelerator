#ifndef __UTIL__
#define __UTIL__

#define HBM_DATA_WIDTH 512
#define RPTR_WIDTH     32
#define ROW_WIDTH      32
#define COL_WIDTH      32
#define VAL_WIDTH      32
#define RPTR_BLK_SIZE  (HBM_DATA_WIDTH/RPTR_WIDTH)
#define CV_BLK_SIZE    (HBM_DATA_WIDTH/(COL_WIDTH+VAL_WIDTH))

#define MBL_N_HBM_CHANNELS 4
#define MCS_N_HBM_CHANNELS 8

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

    void LoadSparseMatrixFromCSV(std::string filepath_ptr,
                                 std::string filepath_idxval,
                                 SparseMatrix& matrix);
    void ConvertSparseMatrixToBinary(SparseMatrix &matrix,
                                     std::vector<uint8_t>& ptr_bin,
                                     std::vector<uint8_t>& idxval_bin);


} // namespace spm

#endif

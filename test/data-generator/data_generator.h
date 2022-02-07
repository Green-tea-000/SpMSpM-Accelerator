#ifndef __DATA_GENERATOR__
#define __DATA_GENERATOR__

#include <iostream>
#include <iomanip>
#include <string>
#include <vector>
#include <cstdlib>
#include <cmath>
#include <random>
#include <bitset>
#include <sstream>
#include <cassert>
#include <fstream>

namespace sparse_matrix {

    enum SparseMatrixFormat {
        kCSR,
        kCSC
    };

    struct ValueIndex {
        int value;
        int index;
    };

    struct SparseMatrix {
        int n_rows;
        int n_cols;
        SparseMatrixFormat format;
        std::vector<int> pointer_array;
        std::vector<std::vector<ValueIndex>> value_index_array;
    };

    class DataGenerator {
    private:
        std::string FixedPointToBinaryString(float fixed_point_number,
                                             int n_total_bits,
                                             int n_fractional_bits);
        std::string BinaryStringToVerilogHex(std::string binary_string,
                                             bool with_bit_width,
                                             bool zero_padding);
        std::string PointerToVerilogHex(int pointer, int bit_width);
        std::string ValueIndexToVerilogHex(ValueIndex value_index,
                                           int value_bit_width,
                                           int index_bit_width);
        std::string GetSparseMatrixFormatName(SparseMatrixFormat format);
        void SparseVectorAddition(std::vector<ValueIndex>& vector_a,
                                  std::vector<ValueIndex>& vector_b,
                                  std::vector<ValueIndex>& vector_sum);
        
    public:
        DataGenerator() {};
        ~DataGenerator() {};

        void PrintSparseMatrix(SparseMatrix matrix);
        void GenerateSparseMatrix(int n_rows, int n_cols, float sparsity_ratio,
                                  int value_bit_width, SparseMatrixFormat format,
                                  int rand_seed,
                                  SparseMatrix& matrix,
                                  std::string data_dir,
                                  std::string matrix_name);
        void SparseMatrixAddition(SparseMatrix& matrix_a,
                                  SparseMatrix& matrix_b,
                                  SparseMatrix& matrix_sum);
    };

} // name space sparse_matrix

#endif // !__DATA_GENERATOR__

#include "util.h"

#include <vector>
#include <algorithm>
#include <random>

#define N_WAYS (8)

#define N_ROWS (100)
#define N_COLS (100)

#define ROW_WIDTH  (32)
#define COL_WIDTH  (32)
#define VAL_WIDTH  (32)
#define DATA_WIDTH (ROW_WIDTH+COL_WIDTH+VAL_WIDTH+2)

int main() {
    int n_rows = N_ROWS;
    int n_cols = N_COLS;

    int n_sorted_sequences = N_WAYS;

    std::vector<std::mt19937> index_rand;
    std::vector<std::mt19937> data_rand;
    std::vector<std::vector<int>> coo;
    std::vector<int> n_bundles;

    index_rand.resize(n_sorted_sequences);
    data_rand.resize(n_sorted_sequences);
    coo.resize(n_sorted_sequences);
    n_bundles.resize(n_sorted_sequences);

    for (int i = 0; i < n_sorted_sequences; i++) {
        index_rand[i].seed(2022 + 2021 * i);
        data_rand[i].seed(94 + 89 * i);
        n_bundles[i] = 100;
    }

    for (int i = 0; i < n_sorted_sequences; i++) {
        for (int j = 0; j < 2 * (n_bundles[i] - 1); j++) {
            int x = index_rand[i]() % (n_rows * n_cols);
            coo[i].push_back(x);
        }
    }

    for (int i = 0; i < n_sorted_sequences; i++) {
        std::sort(coo[i].begin(), coo[i].end()); // ascending order
    }

    // int padding_bits = ((int) ((DATA_WIDTH + 7) / 8)) * 8 - DATA_WIDTH;
    int padding_bits = (1 << ((int) std::log2(DATA_WIDTH-1) + 1)) - DATA_WIDTH;
    for (int i = 0; i < n_sorted_sequences; i++) {
        std::string filepath = "mtdata/iseq_" + std::to_string(i) + ".bin";
        std::ofstream dfile(filepath, std::ios_base::binary);
        for (int k = 0; k < n_bundles[i]; k++) {
            bool is_tail = (k == n_bundles[i] - 1)? true : false;
            bool is_valid = true;
            for (int j = 0; j < 2; j++) {
                // more complex test pattern
                is_tail = (k == n_bundles[i] - 2 && j == 1)? !is_tail : is_tail;
                            
                int index = (is_tail)? 0 : coo[i][k * 2 + j];
                int rindex = index / n_rows;
                int cindex = index % n_rows;
                            
                int value = (is_tail)? 0 : (data_rand[i]() % (n_rows + n_cols));

                std::string val_string = FixedPointToBinaryString(value, VAL_WIDTH, 0);
                std::string col_string = FixedPointToBinaryString(cindex, COL_WIDTH, 0);
                std::string row_string = FixedPointToBinaryString(rindex, ROW_WIDTH, 0);
                std::string tail_bit = (is_tail)? "1" : "0";
                std::string valid_bit = (is_valid)? "1" : "0";

                std::string binary_string = valid_bit + tail_bit + row_string + col_string + val_string;
                for (int h = 0; h < padding_bits; h++) {
                    binary_string = "0" + binary_string;
                }

                std::string hex_string = BinaryStringToVerilogHex(binary_string, false, true);

                std::vector<uint8_t> uint8_vector;
                HexStringToUInt8Vector(hex_string, uint8_vector);

                uint8_t* uint8_array = uint8_vector.data();
                dfile.write((char*)uint8_array, uint8_vector.size());
            }
        }
        dfile.close();
    }

    exit(EXIT_SUCCESS);
}

#include "util.h"

int main() {
    int n_rows = 10;
    int n_cols = 10;
    double density = 0.3;
    int value_max = 30;
    spm::SparseMatrixFormat format = spm::kCSR;
    int rand_seed = 123456;
    spm::SparseMatrix m;
    std::vector<spm::SparseMatrix> pm;
    int n_memory_channels = 4;

    spm::GenerateSparseMatrix(n_rows, n_cols, density, value_max, format, rand_seed, m);
    spm::PrintValueIndexArray(m);
    spm::PrintSparseMatrixToCSV(m, "spmdata/randmat");
    std::cout << "========================\n";

    spm::SplitSparseMatrix(m, n_memory_channels, pm);
    for (int i = 0; i < n_memory_channels; i++) {
        std::cout << "memory channel " << i << ":\n";
        spm::PrintSparseMatrix(pm[i]);
        spm::PrintSparseMatrixToCSV(pm[i], "spmdata/randmat" + std::to_string(i));
    }

    exit(EXIT_SUCCESS);
}

#include "data_generator.h"

int main(int argc, char **argv) {
    sparse_matrix::DataGenerator data_generator;
    sparse_matrix::SparseMatrix matrix_a;
    sparse_matrix::SparseMatrix matrix_b;
    sparse_matrix::SparseMatrix matrix_sum;

    data_generator.GenerateSparseMatrix(4, 4, 0.8, 5,
                                        sparse_matrix::kCSR, 2021,
                                        matrix_a, "data/", "a");
    data_generator.GenerateSparseMatrix(4, 4, 0.6, 5,
                                        sparse_matrix::kCSR, 2022,
                                        matrix_b, "data/", "b");

    data_generator.SparseMatrixAddition(matrix_a, matrix_b, matrix_sum);
    std::cout << "matrix a:\n";
    data_generator.PrintSparseMatrix(matrix_a);
    std::cout << "matrix b:\n";
    data_generator.PrintSparseMatrix(matrix_b);
    std::cout << "matrix sum:\n";
    data_generator.PrintSparseMatrix(matrix_sum);

    exit(EXIT_SUCCESS);
}

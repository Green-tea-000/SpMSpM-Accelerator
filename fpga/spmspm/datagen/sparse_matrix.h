#ifndef __SPARSE_MATRIX__
#define __SPARSE_MATRIX__

#include <vector>

namespace spm {

    enum SparseMatrixFormat {
        kCSR,
        kCSC
    };

    struct ValueIndex {
        float value;
        int index;
    };

    struct SparseMatrix {
        int n_rows;
        int n_cols;
        SparseMatrixFormat format;
        std::vector<int> pointer_array;
        std::vector<std::vector<ValueIndex>> value_index_array;
    };

} // namespace spm

#endif // !__SPARSE_MATRIX__

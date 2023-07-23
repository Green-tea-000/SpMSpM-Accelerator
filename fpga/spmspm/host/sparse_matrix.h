#ifndef __SPARSE_MATRIX__
#define __SPARSE_MATRIX__

#include <vector>

namespace spm {

    struct ValueIndex {
        float value;
        int index;
    };

    struct SparseMatrix {
        std::vector<int> pointer_array;
        std::vector<ValueIndex> value_index_array;
    };

} // namespace spm

#endif // !__SPARSE_MATRIX__

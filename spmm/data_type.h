#ifndef __DATA_TYPE__
#define __DATA_TYPE__

#include <cassert>

namespace spmm {

    typedef int MatrixDataType;

    class COOTuple {
    private:
        int row_index_;
        int col_index_;
        MatrixDataType value_;

        bool valid_;
        bool tail_;

    public:
        COOTuple(int rindex, int cindex, MatrixDataType value, bool valid, bool tail);
        ~COOTuple() {};

        int GetRowIndex();
        int GetColIndex();
        MatrixDataType GetValue();
        bool IsValid();
        bool IsTail();
    };

} // name space spmm

#endif // !__DATA_TYPE__

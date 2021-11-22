#include "data_type.h"

namespace spmm {

    COOTuple::COOTuple(int rindex, int cindex, MatrixDataType value, bool valid, bool tail)
        : row_index_(rindex),
          col_index_(cindex),
          value_(value),
          valid_(valid),
          tail_(tail) {
        assert(rindex >= 0);
        assert(cindex >= 0);
    }

    int COOTuple::GetRowIndex() {
        return row_index_;
    }
        
    int COOTuple::GetColIndex() {
        return col_index_;
    }
        
    MatrixDataType COOTuple::GetValue() {
        return value_;
    }
        
    bool COOTuple::IsValid() {
        return valid_;
    }
        
    bool COOTuple::IsTail() {
        return tail_;
    }

} // name space spmm

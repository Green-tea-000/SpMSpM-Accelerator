#ifndef __MERGE_FIFO__
#define __MERGE_FIFO__

#include <deque>
#include <cassert>
#include "data_type.h"
#include "spmm_config.h"

namespace spmm {

    class MergeFIFO {
    private:
        std::deque<COOTuple *> buffer_;
        int size_;

    public:
        MergeFIFO(SpMMConfiguration &config);
        ~MergeFIFO() {};
        int GetOccupancy();
        bool IsEmpty();
        bool IsFull();
        void Push(COOTuple *t);
        COOTuple *Pop();
        COOTuple *Peek();
        void PeekMultipleElements(int n_elements, COOTuple *a[]);
    };

} // name space spmm

#endif // !__MERGE_FIFO__

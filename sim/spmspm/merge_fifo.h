#ifndef __MERGE_FIFO__
#define __MERGE_FIFO__

#include <deque>
#include <cassert>
#include "data_type.h"
#include "spmspm_config.h"

namespace spmspm {

    class MergeFIFO {
    private:
        std::deque<COOTuple *> buffer_;
        int size_;

    public:
        MergeFIFO(SpMSpMConfiguration &config);
        ~MergeFIFO() {};
        int GetOccupancy();
        bool IsEmpty();
        bool IsFull();
        void Push(COOTuple *t);
        COOTuple *Pop();
        COOTuple *Peek();
        void PeekMultipleElements(int n_elements, COOTuple *a[]);
    };

} // name space spmspm

#endif // !__MERGE_FIFO__

#include "merge_fifo.h"

namespace spmspm {

    MergeFIFO::MergeFIFO(SpMSpMConfiguration &config) {
        int merge_fifo_size;
        merge_fifo_size = config.GetInt("merge_fifo_size");
        size_ = merge_fifo_size;
    }

    bool MergeFIFO::IsEmpty() {
        int curr_occupancy;
        curr_occupancy = GetOccupancy();
        return (curr_occupancy == 0);
    }

    bool MergeFIFO::IsFull() {
        int curr_occupancy;
        curr_occupancy = GetOccupancy();
        return (curr_occupancy == size_);
    }
    
    int MergeFIFO::GetOccupancy() {
        return (int)buffer_.size();
    }

    void MergeFIFO::Push(COOTuple *t) {
        assert(!IsFull());
        buffer_.push_back(t);
    }

    COOTuple *MergeFIFO::Pop() {
        assert(!IsEmpty());
        COOTuple *t;
        t = buffer_.front();
        buffer_.pop_front();
        return t;
    }

    COOTuple *MergeFIFO::Peek() {
        assert(!IsEmpty());
        COOTuple *t;
        t = buffer_.front();
        return t;
    }

    void MergeFIFO::PeekMultipleElements(int n_elements, COOTuple *a[]) {
        int curr_occupancy;
        curr_occupancy = GetOccupancy();
        assert(curr_occupancy >= n_elements);
        std::deque<COOTuple *>::iterator iter = buffer_.begin();
        for (int i = 0; i < n_elements; i++) {
            a[i] = *iter;
            iter++;
        }
    }

} // name space spmspm
